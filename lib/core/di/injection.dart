import 'package:code_store_core/code_store_core.dart';
import 'package:code_store_file_import/code_store_file_import.dart';
import 'package:code_store_geo/code_store_geo.dart';
import 'package:code_store_share/code_store_share.dart';
import 'package:code_store_video_export/code_store_video_export.dart';

Future<void> setupDI() async {
  setupCoreDI();
  setupShareDI();
  setupGeoDI();
  setupFileImportDI();
  setupVideoExportDI();
}
