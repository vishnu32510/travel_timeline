import 'package:code_store_core/code_store_core.dart';
import 'package:code_store_share/code_store_share.dart';

import '../../features/timeline/data/geo_territory_index.dart';

Future<void> setupDI() async {
  setupCoreDI();
  setupShareDI();

  if (!getIt.isRegistered<GeoTerritoryIndex>()) {
    getIt.registerLazySingleton<GeoTerritoryIndex>(() => GeoTerritoryIndex());
  }
}
