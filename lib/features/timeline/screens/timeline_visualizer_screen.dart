import 'package:code_store_theme/code_store_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_theme.dart';
import '../cubit/timeline_cubit.dart';
import '../cubit/timeline_state.dart';
import '../widgets/atlas_conquest_map.dart';
import '../widgets/dynamic_mode_footer.dart';
import '../widgets/territory_passport_sheet.dart';
import '../widgets/trip_header_banner.dart';
import '../widgets/upload_sync_overlay.dart';

/// Single-screen Editorial Atlas Travel Timeline Visualizer.
///
/// Opens with a glassmorphic upload/demo card floating over the live world atlas,
/// then transitions seamlessly into the 9:16 Reel-style conquering animation.
class TimelineVisualizerScreen extends StatefulWidget {
  const TimelineVisualizerScreen({super.key});

  @override
  State<TimelineVisualizerScreen> createState() =>
      _TimelineVisualizerScreenState();
}

class _TimelineVisualizerScreenState extends State<TimelineVisualizerScreen>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _lastTick = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _onTick(Duration elapsed) {
    if (_lastTick == Duration.zero) {
      _lastTick = elapsed;
      return;
    }
    final dt = (elapsed - _lastTick).inMicroseconds / 1000000.0;
    _lastTick = elapsed;
    if (dt <= 0 || dt > 0.25) return;

    final cubit = context.read<TimelineCubit>();
    if (cubit.state.isPlaying) {
      cubit.advanceFrame(dt);
    }
  }

  void _toggleAtlasTheme(BuildContext context) {
    context.read<ThemeBloc>().add(const ThemeEventCycleNext());
  }

  void _showExportGuide(BuildContext context, AtlasPalette palette) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => ExportGuideSheet(palette: palette),
    );
  }

  void _showTerritoryPassport(BuildContext context, AtlasPalette palette) {
    final cubit = context.read<TimelineCubit>();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: TerritoryPassportSheet(
          geoIndex: cubit.geoIndex,
          palette: palette,
        ),
      ),
    );
  }

  void _showYearPicker(
    BuildContext context,
    TimelineState state,
    AtlasPalette palette,
  ) {
    final dataset = state.dataset;
    if (dataset == null) return;
    final cubit = context.read<TimelineCubit>();

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: palette.chromeBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(
            top: BorderSide(color: palette.accentGold.withValues(alpha: 0.25)),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.progressTrack,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Select Timeline Window',
                style: TextStyle(
                  color: palette.chromeTextPrimary,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${dataset.sourceName} · ${dataset.detectedFormat}',
                style: TextStyle(
                  color: palette.chromeTextSecondary,
                  fontSize: 12,
                ),
              ),
              const SizedBox(height: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 320),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    _YearOptionTile(
                      label: 'All Time',
                      bundle: dataset.bundleFor(null),
                      selected: state.selectedYear == null,
                      palette: palette,
                      onTap: () {
                        Navigator.pop(ctx);
                        cubit.selectYear(null);
                      },
                    ),
                    for (final year in dataset.availableYears)
                      _YearOptionTile(
                        label: '$year',
                        bundle: dataset.bundleFor(year),
                        selected: state.selectedYear == year,
                        palette: palette,
                        onTap: () {
                          Navigator.pop(ctx);
                          cubit.selectYear(year);
                        },
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ThemeBloc, ThemeState>(
      builder: (context, themeState) {
        final palette = TravelTimelineTheme.paletteFor(
          themeState.currentThemeId,
        );

        return BlocBuilder<TimelineCubit, TimelineState>(
          builder: (context, state) {
            final cubit = context.read<TimelineCubit>();
            final isReady = state.status == TimelineLoadStatus.ready;

            return Scaffold(
              backgroundColor: palette.chromeBg,
              body: Stack(
                fit: StackFit.expand,
                children: [
                  // Main 3-tier Reel layout: Top Banner + Atlas Map + Dynamic Mode Footer
                  Column(
                    children: [
                      if (isReady)
                        TripHeaderBanner(
                          state: state,
                          palette: palette,
                          onTapYearSelector: () =>
                              _showYearPicker(context, state, palette),
                          onToggleTheme: () => _toggleAtlasTheme(context),
                          onUploadNew: cubit.resetToUpload,
                          onToggleCleanMode: cubit.toggleCleanRecordMode,
                        ),
                      Expanded(
                        child: GestureDetector(
                          onTap: () {
                            if (state.cleanRecordMode) {
                              cubit.toggleCleanRecordMode();
                            }
                          },
                          child: AtlasConquestMap(
                            state: state,
                            geoIndex: cubit.geoIndex,
                            palette: palette,
                          ),
                        ),
                      ),
                      if (isReady)
                        DynamicModeFooter(
                          state: state,
                          palette: palette,
                          onTogglePlayPause: cubit.togglePlayPause,
                          onReplay: cubit.replay,
                          onCycleSpeed: cubit.cycleSpeed,
                          onToggleFollow: cubit.toggleFollowCamera,
                          onJumpToTrip: cubit.jumpToTrip,
                          onOpenPassport: () =>
                              _showTerritoryPassport(context, palette),
                        ),
                    ],
                  ),

                  // Exit Clean Mode subtle hint chip
                  if (isReady && state.cleanRecordMode)
                    Positioned(
                      top: MediaQuery.paddingOf(context).top + 8,
                      right: 12,
                      child: GestureDetector(
                        onTap: cubit.toggleCleanRecordMode,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.4),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Text(
                            'Tap to show controls',
                            style: TextStyle(
                              color: Colors.white70,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Upload / Sync Overlay when idle, syncing, or error
                  if (!isReady)
                    UploadSyncOverlay(
                      state: state,
                      palette: palette,
                      onPickFile: cubit.pickAndSyncTimelineFile,
                      onLoadDemo: cubit.loadDemoTimeline,
                      onShowExportGuide: () =>
                          _showExportGuide(context, palette),
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _YearOptionTile extends StatelessWidget {
  final String label;
  final dynamic bundle;
  final bool selected;
  final AtlasPalette palette;
  final VoidCallback onTap;

  const _YearOptionTile({
    required this.label,
    required this.bundle,
    required this.selected,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final trips = bundle?.trips.length ?? 0;
    final states = bundle?.allStateIds.length ?? 0;
    final countries = bundle?.allCountryIds.length ?? 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? palette.accentGold.withValues(alpha: 0.16)
                : palette.chromeSurface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? palette.accentGold
                  : Colors.white.withValues(alpha: 0.06),
            ),
          ),
          child: Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  color: selected
                      ? palette.accentGold
                      : palette.chromeTextPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const Spacer(),
              Text(
                '$trips trips · $states states · $countries countries',
                style: TextStyle(
                  color: palette.chromeTextSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
