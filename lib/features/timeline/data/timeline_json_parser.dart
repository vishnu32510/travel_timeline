import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:latlong2/latlong.dart';

import '../models/travel_mode.dart';
import '../models/travel_trip.dart';
import 'route_geometry.dart';

class ParsedTimelineRaw {
  final String detectedFormat;
  final int rawEntryCount;
  final List<RawVisit> visits;
  final List<RawActivity> activities;
  final List<RawPathPoint> pathPoints;

  const ParsedTimelineRaw({
    required this.detectedFormat,
    required this.rawEntryCount,
    required this.visits,
    required this.activities,
    required this.pathPoints,
  });
}

/// Deterministic, 100% offline parser supporting all 4 Google Maps Timeline formats:
/// 1. iOS on-device export (`Timeline.json` / `location-history.json`, top-level `List`)
/// 2. Android on-device export (`Timeline.json`, root `Map` with `semanticSegments`)
/// 3. Legacy Google Takeout Semantic Location History (`timelineObjects`)
/// 4. Legacy Google Takeout `Records.json` (`locations` with `latitudeE7`/`longitudeE7`)
/// Plus automatic `.zip` archive extraction!
class TimelineJsonParser {
  TimelineJsonParser._();

  /// Parses raw file bytes (`.json` or `.zip`).
  static ParsedTimelineRaw parseBytes(Uint8List bytes, {String fileName = ''}) {
    final lower = fileName.toLowerCase();
    final isZip =
        lower.endsWith('.zip') ||
        (bytes.length >= 4 &&
            bytes[0] == 0x50 &&
            bytes[1] == 0x4B &&
            bytes[2] == 0x03 &&
            bytes[3] == 0x04);

    if (isZip) {
      return _parseZipArchive(bytes);
    }

    final text = utf8.decode(bytes, allowMalformed: true);
    return parseJsonString(text);
  }

  static ParsedTimelineRaw _parseZipArchive(Uint8List bytes) {
    final archive = ZipDecoder().decodeBytes(bytes);
    final visits = <RawVisit>[];
    final activities = <RawActivity>[];
    final pathPoints = <RawPathPoint>[];
    int totalEntries = 0;
    final formats = <String>{};

    // Prioritize semantic JSONs over huge raw Records.json if both exist in Takeout
    final jsonFiles = archive.files
        .where(
          (f) =>
              f.isFile &&
              f.name.toLowerCase().endsWith('.json') &&
              !f.name.contains('__MACOSX') &&
              !f.name.toLowerCase().contains('settings.json'),
        )
        .toList();

    final hasSemantic = jsonFiles.any(
      (f) =>
          f.name.toLowerCase().contains('semantic') ||
          f.name.toLowerCase().contains('timeline') ||
          f.name.toLowerCase().contains('location-history'),
    );

    for (final file in jsonFiles) {
      final lower = file.name.toLowerCase();
      if (hasSemantic && lower.endsWith('records.json')) continue;
      try {
        final content = utf8.decode(
          file.content as List<int>,
          allowMalformed: true,
        );
        final parsed = parseJsonString(content);
        if (parsed.visits.isNotEmpty ||
            parsed.activities.isNotEmpty ||
            parsed.pathPoints.isNotEmpty) {
          visits.addAll(parsed.visits);
          activities.addAll(parsed.activities);
          pathPoints.addAll(parsed.pathPoints);
          totalEntries += parsed.rawEntryCount;
          formats.add(parsed.detectedFormat);
        }
      } catch (_) {
        // Ignore unrelated JSON files inside Takeout zip
      }
    }

    if (visits.isEmpty && activities.isEmpty && pathPoints.isEmpty) {
      throw const FormatException(
        'No recognized Google Maps Timeline JSON found inside the ZIP archive.',
      );
    }

    visits.sort((a, b) => a.startTime.compareTo(b.startTime));
    activities.sort((a, b) => a.startTime.compareTo(b.startTime));
    pathPoints.sort((a, b) => a.time.compareTo(b.time));

    return ParsedTimelineRaw(
      detectedFormat: 'ZIP (${formats.join(', ')})',
      rawEntryCount: totalEntries,
      visits: visits,
      activities: activities,
      pathPoints: pathPoints,
    );
  }

  static ParsedTimelineRaw parseJsonString(String jsonText) {
    final decoded = jsonDecode(jsonText);

    if (decoded is List<dynamic>) {
      return _parseSemanticList(
        decoded,
        formatLabel: 'iOS On-Device Timeline JSON',
      );
    }

    if (decoded is Map<String, dynamic>) {
      if (decoded['semanticSegments'] is List<dynamic>) {
        return _parseSemanticList(
          decoded['semanticSegments'] as List<dynamic>,
          formatLabel: 'Android On-Device Timeline JSON',
        );
      }
      if (decoded['timelineObjects'] is List<dynamic>) {
        return _parseTakeoutSemantic(
          decoded['timelineObjects'] as List<dynamic>,
        );
      }
      if (decoded['locations'] is List<dynamic>) {
        return _parseTakeoutRecords(decoded['locations'] as List<dynamic>);
      }
    }

    throw const FormatException(
      'Unrecognized JSON structure. Expected Google Maps Timeline.json, '
      'location-history.json, Records.json, or Semantic Location History.',
    );
  }

  /// Parses both Android `semanticSegments` and iOS root array entries.
  static ParsedTimelineRaw _parseSemanticList(
    List<dynamic> list, {
    required String formatLabel,
  }) {
    final visits = <RawVisit>[];
    final activities = <RawActivity>[];
    final pathPoints = <RawPathPoint>[];

    for (final raw in list) {
      if (raw is! Map<String, dynamic>) continue;
      final startTime = _parseDateTime(raw['startTime']);
      final endTime = _parseDateTime(raw['endTime']) ?? startTime;
      if (startTime == null || endTime == null) continue;

      // 1. Visit
      final visitMap = raw['visit'];
      if (visitMap is Map<String, dynamic>) {
        final top = visitMap['topCandidate'] as Map<String, dynamic>?;
        final loc = _parseCoordinate(
          top?['placeLocation'] ?? visitMap['placeLocation'],
        );
        if (loc != null) {
          final semType = (top?['semanticType'] as String? ?? '').toLowerCase();
          visits.add(
            RawVisit(
              startTime: startTime,
              endTime: endTime,
              location: loc,
              isHome: semType.contains('home'),
              isWork: semType.contains('work'),
            ),
          );
        }
      }

      // 2. Activity
      final actMap = raw['activity'];
      if (actMap is Map<String, dynamic>) {
        final startLoc = _parseCoordinate(actMap['start']);
        final endLoc = _parseCoordinate(actMap['end']);
        if (startLoc != null && endLoc != null) {
          final top = actMap['topCandidate'] as Map<String, dynamic>?;
          final mode = TravelMode.fromRaw(top?['type'] as String?);
          final distMeters = _parseDouble(actMap['distanceMeters']);
          final distKm = (distMeters != null && distMeters > 0)
              ? distMeters / 1000.0
              : RouteGeometry.haversineKm(startLoc, endLoc);

          final nestedPath = _extractTimelinePath(
            actMap['timelinePath'],
            startTime,
          );

          activities.add(
            RawActivity(
              startTime: startTime,
              endTime: endTime,
              start: startLoc,
              end: endLoc,
              distanceKm: distKm,
              mode: mode,
              waypoints: nestedPath.map((e) => e.point).toList(growable: false),
            ),
          );
        }
      }

      // 3. Sibling timelinePath (common in iOS & Android exports)
      if (raw['timelinePath'] is List<dynamic>) {
        final extracted = _extractTimelinePath(raw['timelinePath'], startTime);
        pathPoints.addAll(extracted);
      }
    }

    visits.sort((a, b) => a.startTime.compareTo(b.startTime));
    activities.sort((a, b) => a.startTime.compareTo(b.startTime));
    pathPoints.sort((a, b) => a.time.compareTo(b.time));

    return ParsedTimelineRaw(
      detectedFormat: formatLabel,
      rawEntryCount: list.length,
      visits: visits,
      activities: activities,
      pathPoints: pathPoints,
    );
  }

  /// Parses legacy Takeout `Semantic Location History` (`timelineObjects`).
  static ParsedTimelineRaw _parseTakeoutSemantic(List<dynamic> list) {
    final visits = <RawVisit>[];
    final activities = <RawActivity>[];

    for (final raw in list) {
      if (raw is! Map<String, dynamic>) continue;

      final placeVisit = raw['placeVisit'];
      if (placeVisit is Map<String, dynamic>) {
        final dur = placeVisit['duration'] as Map<String, dynamic>?;
        final startTime = _parseDateTime(
          dur?['startTimestamp'] ?? dur?['startTimestampMs'],
        );
        final endTime =
            _parseDateTime(dur?['endTimestamp'] ?? dur?['endTimestampMs']) ??
            startTime;
        final locMap = placeVisit['location'] as Map<String, dynamic>?;
        final loc = _parseCoordinate(locMap);
        if (startTime != null && endTime != null && loc != null) {
          final semantic = (locMap?['semanticType'] as String? ?? '')
              .toLowerCase();
          visits.add(
            RawVisit(
              startTime: startTime,
              endTime: endTime,
              location: loc,
              isHome: semantic.contains('home'),
              isWork: semantic.contains('work'),
            ),
          );
        }
      }

      final actSeg = raw['activitySegment'];
      if (actSeg is Map<String, dynamic>) {
        final dur = actSeg['duration'] as Map<String, dynamic>?;
        final startTime = _parseDateTime(
          dur?['startTimestamp'] ?? dur?['startTimestampMs'],
        );
        final endTime =
            _parseDateTime(dur?['endTimestamp'] ?? dur?['endTimestampMs']) ??
            startTime;
        final startLoc = _parseCoordinate(actSeg['startLocation']);
        final endLoc = _parseCoordinate(actSeg['endLocation']);
        if (startTime != null &&
            endTime != null &&
            startLoc != null &&
            endLoc != null) {
          final mode = TravelMode.fromRaw(actSeg['activityType'] as String?);
          final distM = _parseDouble(actSeg['distance']);
          final distKm = (distM != null && distM > 0)
              ? distM / 1000.0
              : RouteGeometry.haversineKm(startLoc, endLoc);

          final waypoints = <LatLng>[];
          final wpPath = actSeg['waypointPath'] as Map<String, dynamic>?;
          if (wpPath?['waypoints'] is List<dynamic>) {
            for (final wp in wpPath!['waypoints'] as List<dynamic>) {
              final pt = _parseCoordinate(wp);
              if (pt != null) waypoints.add(pt);
            }
          }
          final rawPath = actSeg['simplifiedRawPath'] as Map<String, dynamic>?;
          if (waypoints.isEmpty && rawPath?['points'] is List<dynamic>) {
            for (final p in rawPath!['points'] as List<dynamic>) {
              final pt = _parseCoordinate(p);
              if (pt != null) waypoints.add(pt);
            }
          }

          activities.add(
            RawActivity(
              startTime: startTime,
              endTime: endTime,
              start: startLoc,
              end: endLoc,
              distanceKm: distKm,
              mode: mode,
              waypoints: waypoints,
            ),
          );
        }
      }
    }

    visits.sort((a, b) => a.startTime.compareTo(b.startTime));
    activities.sort((a, b) => a.startTime.compareTo(b.startTime));

    return ParsedTimelineRaw(
      detectedFormat: 'Google Takeout Semantic History',
      rawEntryCount: list.length,
      visits: visits,
      activities: activities,
      pathPoints: const [],
    );
  }

  /// Parses legacy Takeout `Records.json` (`locations[]`) into downsampled visits & legs.
  static ParsedTimelineRaw _parseTakeoutRecords(List<dynamic> list) {
    final visits = <RawVisit>[];
    final activities = <RawActivity>[];

    LatLng? prevLoc;
    DateTime? prevTime;
    final currentTrack = <LatLng>[];

    for (final raw in list) {
      if (raw is! Map<String, dynamic>) continue;
      final loc = _parseCoordinate(raw);
      final time = _parseDateTime(raw['timestamp'] ?? raw['timestampMs']);
      if (loc == null || time == null) continue;

      if (prevLoc == null || prevTime == null) {
        prevLoc = loc;
        prevTime = time;
        currentTrack.add(loc);
        visits.add(RawVisit(startTime: time, endTime: time, location: loc));
        continue;
      }

      final distKm = RouteGeometry.haversineKm(prevLoc, loc);
      if (distKm < 10.0) {
        // Skip noisy local points for performance
        continue;
      }

      final hours = math.max(
        0.05,
        time.difference(prevTime).inSeconds / 3600.0,
      );
      final speedKmh = distKm / hours;
      final mode = (distKm > 400 && speedKmh > 180)
          ? TravelMode.flight
          : TravelMode.drive;

      activities.add(
        RawActivity(
          startTime: prevTime,
          endTime: time,
          start: prevLoc,
          end: loc,
          distanceKm: distKm,
          mode: mode,
          waypoints: [prevLoc, loc],
        ),
      );
      visits.add(RawVisit(startTime: time, endTime: time, location: loc));
      prevLoc = loc;
      prevTime = time;
    }

    return ParsedTimelineRaw(
      detectedFormat: 'Google Takeout Records.json',
      rawEntryCount: list.length,
      visits: visits,
      activities: activities,
      pathPoints: const [],
    );
  }

  static List<RawPathPoint> _extractTimelinePath(
    dynamic rawList,
    DateTime segmentStart,
  ) {
    if (rawList is! List<dynamic>) return const [];
    final out = <RawPathPoint>[];
    for (final entry in rawList) {
      if (entry is! Map<String, dynamic>) continue;
      final pt = _parseCoordinate(entry['point']);
      if (pt == null) continue;
      DateTime? time = _parseDateTime(entry['time']);
      if (time == null) {
        final offsetMin = _parseDouble(
          entry['durationMinutesOffsetFromStartTime'],
        );
        time = segmentStart.add(
          Duration(seconds: ((offsetMin ?? 0) * 60).round()),
        );
      }
      out.add(RawPathPoint(time: time, point: pt));
    }
    return out;
  }

  /// Parses all known Google coordinate formats:
  /// - `"geo:11.408056,78.197218"` (iOS)
  /// - `"37.4220°, -122.0841°"` (Android)
  /// - `{ "latLng": "37.4220°, -122.0841°" }` (Android wrapped)
  /// - `{ "latitudeE7": 374220000, "longitudeE7": -122084100 }` (Takeout)
  /// - `{ "latE7": ..., "lngE7": ... }` (Takeout waypoints)
  static LatLng? _parseCoordinate(dynamic raw) {
    if (raw == null) return null;

    if (raw is String) {
      var s = raw.trim();
      if (s.startsWith('geo:')) s = s.substring(4);
      s = s.replaceAll('°', '');
      final parts = s.split(',');
      if (parts.length < 2) return null;
      final lat = double.tryParse(parts[0].trim());
      final lng = double.tryParse(parts[1].trim());
      if (lat == null || lng == null) return null;
      if (lat.abs() > 90 || lng.abs() > 180) return null;
      if (lat == 0 && lng == 0) return null;
      return LatLng(lat, lng);
    }

    if (raw is Map<String, dynamic>) {
      if (raw['latLng'] != null) {
        return _parseCoordinate(raw['latLng']);
      }
      if (raw['placeLocation'] != null) {
        return _parseCoordinate(raw['placeLocation']);
      }
      final latE7 = raw['latitudeE7'] ?? raw['latE7'];
      final lngE7 = raw['longitudeE7'] ?? raw['lngE7'];
      if (latE7 is num && lngE7 is num) {
        final lat = latE7.toDouble() / 1e7;
        final lng = lngE7.toDouble() / 1e7;
        if (lat.abs() <= 90 && lng.abs() <= 180 && !(lat == 0 && lng == 0)) {
          return LatLng(lat, lng);
        }
      }
      final lat = _parseDouble(raw['latitude'] ?? raw['lat']);
      final lng = _parseDouble(raw['longitude'] ?? raw['lng'] ?? raw['lon']);
      if (lat != null &&
          lng != null &&
          lat.abs() <= 90 &&
          lng.abs() <= 180 &&
          !(lat == 0 && lng == 0)) {
        return LatLng(lat, lng);
      }
    }
    return null;
  }

  static DateTime? _parseDateTime(dynamic raw) {
    if (raw == null) return null;
    if (raw is int) {
      return DateTime.fromMillisecondsSinceEpoch(raw, isUtc: true);
    }
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return null;
      final asInt = int.tryParse(trimmed);
      if (asInt != null && trimmed.length >= 12) {
        return DateTime.fromMillisecondsSinceEpoch(asInt, isUtc: true);
      }
      return DateTime.tryParse(trimmed)?.toUtc();
    }
    return null;
  }

  static double? _parseDouble(dynamic raw) {
    if (raw == null) return null;
    if (raw is num) return raw.toDouble();
    if (raw is String) return double.tryParse(raw.trim());
    return null;
  }
}
