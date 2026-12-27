import 'package:latlong2/latlong.dart';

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
}
