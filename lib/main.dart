import 'package:code_store_core/code_store_core.dart';
import 'package:code_store_theme/code_store_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'core/config/app_constants.dart';
import 'core/di/injection.dart';
import 'core/theme/app_theme.dart';
import 'features/timeline/cubit/timeline_cubit.dart';
import 'features/timeline/data/geo_territory_index.dart';
import 'features/timeline/data/timeline_cache_service.dart';
import 'features/timeline/screens/timeline_visualizer_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await setupDI();

  runApp(
    ThemeWrapper(
      availableThemes: TravelTimelineTheme.themes,
      initialThemeId: TravelTimelineTheme.editorialId,
      child: BlocProvider(
        create: (_) => TimelineCubit(
          getIt<GeoTerritoryIndex>(),
          cacheService: getIt<TimelineCacheService>(),
        )..initialize(),
        child: const TravelTimelineApp(),
      ),
    ),
  );
}

class TravelTimelineApp extends StatelessWidget {
  const TravelTimelineApp({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ThemeBloc, ThemeState>(
      builder: (context, themeState) {
        return MaterialApp(
          title: AppConstants.appTitle,
          debugShowCheckedModeBanner: false,
          scaffoldMessengerKey: scaffoldMessengerKey,
          theme: themeState.themeData,
          darkTheme: TravelTimelineTheme.midnight.themeData,
          themeMode: themeState.themeMode,
          themeAnimationCurve: Curves.easeInOut,
          themeAnimationDuration: const Duration(milliseconds: 280),
          home: const TimelineVisualizerScreen(),
        );
      },
    );
  }
}
