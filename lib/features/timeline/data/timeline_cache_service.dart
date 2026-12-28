import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../models/travel_trip.dart';

class CachedTimelineSnapshot {
  final TimelineDataset dataset;
  final int? selectedYear;
  final bool useMiles;
  final Set<String> excludedTerritoryIds;
  final HomeBaseInfo? homeBaseOverride;

  const CachedTimelineSnapshot({
    required this.dataset,
    required this.selectedYear,
    required this.useMiles,
    required this.excludedTerritoryIds,
    this.homeBaseOverride,
  });
}

/// Persists the lightweight parsed [TimelineDataset] + user preferences locally
/// on device so reopening RoamLine restores your map instantaneously without
/// re-uploading the raw multi-megabyte JSON.
class TimelineCacheService {
  static const String _fileName = 'roamline_cached_timeline_v1.json';

  Future<File?> _cacheFile() async {
    if (kIsWeb) return null;
    try {
      final dir = await getApplicationDocumentsDirectory();
      return File('${dir.path}/$_fileName');
    } catch (_) {
      return null;
    }
  }

  Future<void> save(CachedTimelineSnapshot snapshot) async {
    try {
      final file = await _cacheFile();
      if (file == null) return;
      final payload = {
        'v': 1,
        'ds': snapshot.dataset.toJson(),
        'sy': snapshot.selectedYear,
        'mi': snapshot.useMiles,
        'ex': snapshot.excludedTerritoryIds.toList(),
        if (snapshot.homeBaseOverride != null)
          'hbo': snapshot.homeBaseOverride!.toJson(),
      };
      await file.writeAsString(jsonEncode(payload), flush: true);
    } catch (_) {
      // Never block playback if disk cache fails
    }
  }

  Future<CachedTimelineSnapshot?> load() async {
    try {
      final file = await _cacheFile();
      if (file == null || !await file.exists()) return null;
      final text = await file.readAsString();
      if (text.isEmpty) return null;
      final map = jsonDecode(text) as Map<String, dynamic>;
      final ds = TimelineDataset.fromJson(map['ds'] as Map<String, dynamic>);
      return CachedTimelineSnapshot(
        dataset: ds,
        selectedYear: map['sy'] as int?,
        useMiles: (map['mi'] as bool?) ?? false,
        excludedTerritoryIds: ((map['ex'] as List<dynamic>?) ?? const [])
            .cast<String>()
            .toSet(),
        homeBaseOverride: map['hbo'] != null
            ? HomeBaseInfo.fromJson(map['hbo'] as Map<String, dynamic>)
            : null,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    try {
      final file = await _cacheFile();
      if (file != null && await file.exists()) {
        await file.delete();
      }
    } catch (_) {}
  }
}
