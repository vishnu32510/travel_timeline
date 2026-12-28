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
  static const double minSignificantLegKm = 12.0;
  static const double inferredFlightDistanceKm = 420.0;
}
