import 'package:code_store_geo/code_store_geo.dart';

import 'geo_territory.dart';
import 'travel_mode.dart';

/// Raw parsed visit extracted from any Google Timeline JSON format.
class RawVisit {
  final DateTime startTime;
  final DateTime endTime;
  final LatLng location;
  final bool isHome;
  final bool isWork;

  const RawVisit({
    required this.startTime,
    required this.endTime,
    required this.location,
    this.isHome = false,
    this.isWork = false,
  });
}

/// Raw parsed activity leg extracted from any Google Timeline JSON format.
class RawActivity {
  final DateTime startTime;
  final DateTime endTime;
  final LatLng start;
  final LatLng end;
  final double distanceKm;
  final TravelMode mode;
  final List<LatLng> waypoints;

  const RawActivity({
    required this.startTime,
    required this.endTime,
    required this.start,
    required this.end,
    required this.distanceKm,
    required this.mode,
    this.waypoints = const [],
  });
}

/// Raw parsed timestamped breadcrumb point (from `timelinePath` or `Records.json`).
class RawPathPoint {
  final DateTime time;
  final LatLng point;

  const RawPathPoint({required this.time, required this.point});
}

/// A single animated leg inside a trip (e.g., Drive St. Cloud -> MSP, Flight MSP -> Tucson).
class TravelLeg {
  final DateTime startTime;
  final DateTime endTime;
  final LatLng start;
  final LatLng end;
  final TravelMode mode;
  final double distanceKm;
  final List<LatLng> renderPoints;
  final String startLabel;
  final String endLabel;
  final String? startAirportCode;
  final String? endAirportCode;
  final List<String> touchedStateIds;
  final List<String> touchedCountryIds;

  const TravelLeg({
    required this.startTime,
    required this.endTime,
    required this.start,
    required this.end,
    required this.mode,
    required this.distanceKm,
    required this.renderPoints,
    required this.startLabel,
    required this.endLabel,
    this.startAirportCode,
    this.endAirportCode,
    this.touchedStateIds = const [],
    this.touchedCountryIds = const [],
  });

  String get displayOrigin =>
      (mode == TravelMode.flight && startAirportCode != null)
          ? startAirportCode!
          : startLabel;

  String get displayDestination =>
      (mode == TravelMode.flight && endAirportCode != null)
          ? endAirportCode!
          : endLabel;

  Map<String, dynamic> toJson() => {
    'st': startTime.millisecondsSinceEpoch,
    'et': endTime.millisecondsSinceEpoch,
    's': [start.latitude, start.longitude],
    'e': [end.latitude, end.longitude],
    'm': mode.name,
    'd': distanceKm,
    'p': renderPoints.map((pt) => [pt.latitude, pt.longitude]).toList(),
    'sl': startLabel,
    'el': endLabel,
    if (startAirportCode != null) 'sa': startAirportCode,
    if (endAirportCode != null) 'ea': endAirportCode,
    'ts': touchedStateIds,
    'tc': touchedCountryIds,
  };

  factory TravelLeg.fromJson(Map<String, dynamic> j) {
    final s = j['s'] as List<dynamic>;
    final e = j['e'] as List<dynamic>;
    final pts = (j['p'] as List<dynamic>).map((pair) {
      final p = pair as List<dynamic>;
      return LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble());
    }).toList();
    return TravelLeg(
      startTime: DateTime.fromMillisecondsSinceEpoch(
        j['st'] as int,
        isUtc: true,
      ),
      endTime: DateTime.fromMillisecondsSinceEpoch(j['et'] as int, isUtc: true),
      start: LatLng((s[0] as num).toDouble(), (s[1] as num).toDouble()),
      end: LatLng((e[0] as num).toDouble(), (e[1] as num).toDouble()),
      mode: TravelMode.values.firstWhere(
        (m) => m.name == j['m'],
        orElse: () => TravelMode.other,
      ),
      distanceKm: (j['d'] as num).toDouble(),
      renderPoints: pts,
      startLabel: j['sl'] as String,
      endLabel: j['el'] as String,
      startAirportCode: j['sa'] as String?,
      endAirportCode: j['ea'] as String?,
      touchedStateIds: (j['ts'] as List<dynamic>).cast<String>(),
      touchedCountryIds: (j['tc'] as List<dynamic>).cast<String>(),
    );
  }
}

/// A grouped journey away from home base (or a distinct multi-leg voyage).
class TravelTrip {
  final int index;
  final String destinationTitle;
  final String originLabel;
  final String destinationLabel;
  final DateTime startTime;
  final DateTime endTime;
  final double distanceKm;
  final List<TravelLeg> legs;
  final LatLng focusPoint;
  final List<TerritoryUnlockEvent> newlyUnlocked;

  const TravelTrip({
    required this.index,
    required this.destinationTitle,
    required this.originLabel,
    required this.destinationLabel,
    required this.startTime,
    required this.endTime,
    required this.distanceKm,
    required this.legs,
    required this.focusPoint,
    this.newlyUnlocked = const [],
  });

  String get subtitle =>
      '$originLabel → $destinationLabel · ${_formatKm(distanceKm)}';

  Map<String, dynamic> toJson() => {
    'i': index,
    'dt': destinationTitle,
    'ol': originLabel,
    'dl': destinationLabel,
    'st': startTime.millisecondsSinceEpoch,
    'et': endTime.millisecondsSinceEpoch,
    'd': distanceKm,
    'l': legs.map((e) => e.toJson()).toList(),
    'f': [focusPoint.latitude, focusPoint.longitude],
    'u': newlyUnlocked.map((e) => e.toJson()).toList(),
  };

  factory TravelTrip.fromJson(Map<String, dynamic> j) {
    final f = j['f'] as List<dynamic>;
    return TravelTrip(
      index: j['i'] as int,
      destinationTitle: j['dt'] as String,
      originLabel: j['ol'] as String,
      destinationLabel: j['dl'] as String,
      startTime: DateTime.fromMillisecondsSinceEpoch(
        j['st'] as int,
        isUtc: true,
      ),
      endTime: DateTime.fromMillisecondsSinceEpoch(j['et'] as int, isUtc: true),
      distanceKm: (j['d'] as num).toDouble(),
      legs: (j['l'] as List<dynamic>)
          .map((e) => TravelLeg.fromJson(e as Map<String, dynamic>))
          .toList(),
      focusPoint: LatLng((f[0] as num).toDouble(), (f[1] as num).toDouble()),
      newlyUnlocked: (j['u'] as List<dynamic>)
          .map((e) => TerritoryUnlockEvent.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }

  static String _formatKm(double km) {
    final rounded = km.round();
    final str = rounded.toString();
    final buf = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) buf.write(',');
      buf.write(str[i]);
    }
    return '${buf.toString()} km';
  }
}

class HomeBaseInfo {
  final LatLng location;
  final String cityName;
  final String stateName;
  final String countryName;
  final String? countryIso2;
  final String? stateId;
  final String? countryId;

  const HomeBaseInfo({
    required this.location,
    required this.cityName,
    required this.stateName,
    required this.countryName,
    this.countryIso2,
    this.stateId,
    this.countryId,
  });

  String get subtitle {
    if (stateName.isNotEmpty && stateName != cityName) {
      return '$cityName, $stateName';
    }
    if (countryName.isNotEmpty && countryName != cityName) {
      return '$cityName, $countryName';
    }
    return cityName;
  }

  Map<String, dynamic> toJson() => {
    'loc': [location.latitude, location.longitude],
    'city': cityName,
    'st': stateName,
    'cn': countryName,
    if (countryIso2 != null) 'iso': countryIso2,
    if (stateId != null) 'sid': stateId,
    if (countryId != null) 'cid': countryId,
  };

  factory HomeBaseInfo.fromJson(Map<String, dynamic> j) {
    final loc = j['loc'] as List<dynamic>;
    return HomeBaseInfo(
      location: LatLng((loc[0] as num).toDouble(), (loc[1] as num).toDouble()),
      cityName: j['city'] as String,
      stateName: j['st'] as String,
      countryName: j['cn'] as String,
      countryIso2: j['iso'] as String?,
      stateId: j['sid'] as String?,
      countryId: j['cid'] as String?,
    );
  }
}

/// Processed summary & trips for a specific year (or All Time).
class TimelineYearBundle {
  final int? year; // null means "All Time"
  final HomeBaseInfo homeBase;
  final List<TravelTrip> trips;
  final Set<String> allStateIds;
  final Set<String> allCountryIds;
  final Map<TravelMode, int> totalModeCounts;
  final double totalDistanceKm;

  const TimelineYearBundle({
    required this.year,
    required this.homeBase,
    required this.trips,
    required this.allStateIds,
    required this.allCountryIds,
    required this.totalModeCounts,
    required this.totalDistanceKm,
  });

  String get title =>
      year == null ? 'My travels on the map' : 'My $year on the map';

  Map<String, dynamic> toJson() => {
    'y': year,
    'hb': homeBase.toJson(),
    't': trips.map((e) => e.toJson()).toList(),
    's': allStateIds.toList(),
    'c': allCountryIds.toList(),
    'mc': {for (final e in totalModeCounts.entries) e.key.name: e.value},
    'd': totalDistanceKm,
  };

  factory TimelineYearBundle.fromJson(Map<String, dynamic> j) {
    final rawMc = (j['mc'] as Map<String, dynamic>?) ?? const {};
    final mc = <TravelMode, int>{};
    for (final entry in rawMc.entries) {
      final mode = TravelMode.values.firstWhere(
        (m) => m.name == entry.key,
        orElse: () => TravelMode.other,
      );
      mc[mode] = (entry.value as num).toInt();
    }
    return TimelineYearBundle(
      year: j['y'] as int?,
      homeBase: HomeBaseInfo.fromJson(j['hb'] as Map<String, dynamic>),
      trips: (j['t'] as List<dynamic>)
          .map((e) => TravelTrip.fromJson(e as Map<String, dynamic>))
          .toList(),
      allStateIds: (j['s'] as List<dynamic>).cast<String>().toSet(),
      allCountryIds: (j['c'] as List<dynamic>).cast<String>().toSet(),
      totalModeCounts: mc,
      totalDistanceKm: (j['d'] as num).toDouble(),
    );
  }
}

/// Complete parsed dataset across all years present in the uploaded file.
class TimelineDataset {
  final String sourceName;
  final String detectedFormat;
  final int rawEntryCount;
  final List<int> availableYears;
  final Map<int?, TimelineYearBundle> yearBundles;

  const TimelineDataset({
    required this.sourceName,
    required this.detectedFormat,
    required this.rawEntryCount,
    required this.availableYears,
    required this.yearBundles,
  });

  TimelineYearBundle? bundleFor(int? year) => yearBundles[year];

  Map<String, dynamic> toJson() => {
    'sn': sourceName,
    'df': detectedFormat,
    'rc': rawEntryCount,
    'ay': availableYears,
    'yb': {
      for (final e in yearBundles.entries)
        (e.key?.toString() ?? 'all'): e.value.toJson(),
    },
  };

  factory TimelineDataset.fromJson(Map<String, dynamic> j) {
    final rawYb = j['yb'] as Map<String, dynamic>;
    final yb = <int?, TimelineYearBundle>{};
    for (final entry in rawYb.entries) {
      final key = entry.key == 'all' ? null : int.tryParse(entry.key);
      yb[key] = TimelineYearBundle.fromJson(
        entry.value as Map<String, dynamic>,
      );
    }
    return TimelineDataset(
      sourceName: j['sn'] as String,
      detectedFormat: j['df'] as String,
      rawEntryCount: (j['rc'] as num).toInt(),
      availableYears: (j['ay'] as List<dynamic>)
          .map((e) => (e as num).toInt())
          .toList(),
      yearBundles: yb,
    );
  }
}
