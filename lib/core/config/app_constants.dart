class AppConstants {
  AppConstants._();

  static const String appName = 'RoamLine';
  static const String appTitle = 'RoamLine: Timeline Visualizer';
  static const String appSubtitle = 'Travel Map & State Unlocks';

  static const String countriesAsset =
      'packages/code_store_geo/assets/geo/countries.json';
  static const String statesAsset =
      'packages/code_store_geo/assets/geo/states.json';
  static const String placesAsset =
      'packages/code_store_geo/assets/geo/places_airports.json';
  static const String demoTimelineAsset = 'assets/sample/demo_timeline.json';

  static const double tripAwayThresholdKm = 55.0;
  /// Minimum leg distance (km) for an inter-city leg in trip playback.
  static const double minSignificantLegKm = 35.0;

  /// Minimum distance (km) to keep a same-city loop (filters suburban errands).
  static const double minSameCityLegKm = 65.0;
  static const double inferredFlightDistanceKm = 420.0;
}
