import 'package:code_store_core/code_store_core.dart';
import 'package:code_store_share/code_store_share.dart';

import '../../features/timeline/data/geo_territory_index.dart';
import '../../features/timeline/data/reel_export_service.dart';
import '../../features/timeline/data/timeline_cache_service.dart';

Future<void> setupDI() async {
  setupCoreDI();
  setupShareDI();

  if (!getIt.isRegistered<GeoTerritoryIndex>()) {
    getIt.registerLazySingleton<GeoTerritoryIndex>(() => GeoTerritoryIndex());
  }
  if (!getIt.isRegistered<TimelineCacheService>()) {
    getIt.registerLazySingleton<TimelineCacheService>(
      () => TimelineCacheService(),
    );
  }
  if (!getIt.isRegistered<ReelExportService>()) {
    getIt.registerLazySingleton<ReelExportService>(() => ReelExportService());
  }
}
