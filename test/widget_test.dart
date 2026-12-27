import 'package:code_store_theme/code_store_theme.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travel_timeline/core/theme/app_theme.dart';
import 'package:travel_timeline/features/timeline/cubit/timeline_cubit.dart';
import 'package:travel_timeline/features/timeline/data/geo_territory_index.dart';
import 'package:travel_timeline/main.dart';

void main() {
  testWidgets('renders RoamLine upload screen cleanly', (tester) async {
    final geo = GeoTerritoryIndex();
    await tester.pumpWidget(
      ThemeWrapper(
        availableThemes: TravelTimelineTheme.themes,
        initialThemeId: TravelTimelineTheme.editorialId,
        child: BlocProvider(
          create: (_) => TimelineCubit(geo),
          child: const TravelTimelineApp(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('RoamLine'), findsOneWidget);
    expect(find.text('Upload Timeline JSON / ZIP'), findsOneWidget);
    expect(find.text('Try 2026 Demo Journey'), findsOneWidget);
  });
}
