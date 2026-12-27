class AppConstants {
  AppConstants._();

  static const String appName = 'RoamLine';
  static const String appTitle = 'RoamLine: Timeline Visualizer';
  static const String appSubtitle = 'Travel Map & State Unlocks';

  static const String countriesAsset = 'assets/geo/countries.json';
  static const String statesAsset = 'assets/geo/states.json';
  static const String placesAsset = 'assets/geo/places_airports.json';
  static const String demoTimelineAsset = 'assets/sample/demo_timeline.json';

  /// Minimum distance from home base (km) to qualify as an away trip.
  static const double tripAwayThresholdKm = 55.0;

  /// Minimum leg distance (km) to include in trip playback.
  static const double minSignificantLegKm = 12.0;

  /// Distance threshold (km) where an unknown fast jump is treated as a flight.
  static const double inferredFlightDistanceKm = 420.0;
}
