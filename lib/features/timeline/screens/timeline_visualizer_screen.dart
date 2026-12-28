import 'package:code_store_core/code_store_core.dart';
import 'package:code_store_geo/code_store_geo.dart';
import 'package:code_store_share/code_store_share.dart';
import 'package:code_store_theme/code_store_theme.dart' hide AtlasPalette;
import 'package:code_store_video_export/code_store_video_export.dart';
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
/// Keeps the main 3-tier Reel layout spotless while putting:
/// - Export MP4 Reel & Share Summary Card PNG behind the top-right share icon
/// - Custom Date Range, Home Base Override, & Clear Saved Data inside the Year sheet
/// - Passport % of World & Mistake Editor on the footer territory pill
/// - km / mi toggle directly on the floating distance pill
class TimelineVisualizerScreen extends StatefulWidget {
  const TimelineVisualizerScreen({super.key});

  @override
  State<TimelineVisualizerScreen> createState() =>
      _TimelineVisualizerScreenState();
}

class _TimelineVisualizerScreenState extends State<TimelineVisualizerScreen>
    with SingleTickerProviderStateMixin {
  final GlobalKey _stageBoundaryKey = GlobalKey();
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
    if (cubit.state.isPlaying && !cubit.state.isExporting) {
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

  void _showExportAndShareSheet(BuildContext context, AtlasPalette palette) {
    final exporter = getIt<IVideoExportService>();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: BoxDecoration(
          color: palette.chromeBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(
            top: BorderSide(color: palette.accentGold.withValues(alpha: 0.3)),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: palette.progressTrack,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Export & Share',
                style: TextStyle(
                  color: palette.chromeTextPrimary,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '100% rendered on-device — ready for Instagram Reels, TikTok & Stories.',
                style: TextStyle(
                  color: palette.chromeTextSecondary,
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 16),
              if (exporter.supportsNativeMp4) ...[
                _ExportActionTile(
                  icon: Icons.bolt_rounded,
                  title: 'Fast Reel Video (MP4 · All Trips)',
                  subtitle:
                      'Exports 100% of trips & states in a crisp ~15–22s Reel',
                  highlighted: true,
                  palette: palette,
                  onTap: () {
                    Navigator.pop(ctx);
                    _runMp4Export(fastReel: true);
                  },
                ),
                const SizedBox(height: 10),
                _ExportActionTile(
                  icon: Icons.movie_creation_outlined,
                  title: 'Full-Length Video (MP4 · Current Speed)',
                  subtitle:
                      'Uncompressed pace across every trip — never cuts off',
                  highlighted: false,
                  palette: palette,
                  onTap: () {
                    Navigator.pop(ctx);
                    _runMp4Export(fastReel: false);
                  },
                ),
                const SizedBox(height: 10),
              ],
              _ExportActionTile(
                icon: Icons.image_outlined,
                title: 'Instant Full Map Card (PNG)',
                subtitle:
                    'Immediately captures ALL conquered states & stats — no wait',
                highlighted: !exporter.supportsNativeMp4,
                palette: palette,
                onTap: () {
                  Navigator.pop(ctx);
                  _runPngSummaryExport();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _runPngSummaryExport() async {
    final cubit = context.read<TimelineCubit>();
    final exporter = getIt<IVideoExportService>();
    final prevClean = cubit.state.cleanRecordMode;
    final prevSpeed = cubit.state.speedMultiplier;

    try {
      cubit.beginExportMode(
        label: 'Capturing summary card…',
        startFromBeginning: false,
      );
      cubit.jumpToSummaryState();
      await Future<void>.delayed(const Duration(milliseconds: 950));
      final path = await exporter.capturePng(
        boundaryKey: _stageBoundaryKey,
        filePrefix: 'roamline_summary',
      );
      cubit.endExportMode(
        restoreCleanMode: prevClean,
        restoreSpeed: prevSpeed,
      );
      getIt<IToastService>().showSuccess('Summary card saved to Photos!');
      await getIt<IShareService>().shareFiles(
        filePaths: [path],
        text: 'My unlocked states & countries on RoamLine',
      );
    } catch (e) {
      cubit.endExportMode(
        restoreCleanMode: prevClean,
        restoreSpeed: prevSpeed,
      );
      getIt<IToastService>().showError('Could not export image: $e');
    }
  }

  Future<void> _runMp4Export({required bool fastReel}) async {
    final cubit = context.read<TimelineCubit>();
    final exporter = getIt<IVideoExportService>();
    final prevClean = cubit.state.cleanRecordMode;
    final prevSpeed = cubit.state.speedMultiplier;

    double? exportSpeed;
    if (fastReel) {
      final totalAt1x = cubit.estimateTotalReplaySecondsAt1x();
      final targetVideoSec = (totalAt1x * 0.45).clamp(10.0, 22.0);
      exportSpeed = (totalAt1x / targetVideoSec).clamp(1.0, 8.0);
    }

    try {
      cubit.beginExportMode(
        label: 'Encoding MP4 Reel…',
        startFromBeginning: true,
        overrideSpeed: exportSpeed,
      );
      await Future<void>.delayed(const Duration(milliseconds: 220));

      final path = await exporter.exportMp4(
        boundaryKey: _stageBoundaryKey,
        filePrefix: 'roamline_reel',
        maxDurationSeconds: null, // Never cut off — export 100% of trips & states!
        stepFrame: (dt) {
          cubit.advanceFrame(dt, silent: true);
          final p = cubit.state.overallReplayProgress;
          final tripNum = (cubit.state.currentTripIndex + 1).clamp(
            1,
            cubit.state.trips.isEmpty ? 1 : cubit.state.trips.length,
          );
          final totalTrips = cubit.state.trips.length;
          cubit.updateExportProgress(
            p,
            label: cubit.state.isFinished
                ? 'Holding finale frame…'
                : 'Encoding Trip $tripNum/$totalTrips… ${(p * 100).round()}%',
          );
          return !cubit.state.isFinished;
        },
        onProgress: (p) {
          if (p >= 0.98) {
            cubit.updateExportProgress(p, label: 'Finalizing MP4 video…');
          }
        },
      );

      cubit.endExportMode(
        restoreCleanMode: prevClean,
        restoreSpeed: prevSpeed,
      );

      if (path != null) {
        getIt<IToastService>().showSuccess('Reel MP4 saved to Photos!');
        await getIt<IShareService>().shareFiles(
          filePaths: [path],
          text: 'My travel replay on RoamLine: Timeline Visualizer',
        );
      }
    } catch (e) {
      cubit.endExportMode(
        restoreCleanMode: prevClean,
        restoreSpeed: prevSpeed,
      );
      getIt<IToastService>().showError('Video export failed: $e');
    }
  }

  Future<void> _pickCustomDateRange(
    BuildContext context,
    TimelineState state,
  ) async {
    final cubit = context.read<TimelineCubit>();
    final years = state.dataset?.availableYears ?? const [];
    final firstYear = years.isNotEmpty ? years.last : 2014;
    final lastYear = years.isNotEmpty ? years.first : DateTime.now().year;

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(firstYear, 1, 1),
      lastDate: DateTime(lastYear, 12, 31),
      initialDateRange: state.hasCustomDateRange
          ? DateTimeRange(
              start: state.customStartDate!,
              end: state.customEndDate!,
            )
          : null,
      helpText: 'Replay a specific vacation or date range',
    );
    if (picked != null && mounted) {
      cubit.setCustomDateRange(picked.start, picked.end);
    }
  }

  void _showHomeBasePicker(BuildContext context, AtlasPalette palette) {
    final cubit = context.read<TimelineCubit>();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => BlocProvider.value(
        value: cubit,
        child: _HomeBasePickerSheet(palette: palette),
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
    final activeHome = state.activeBundle?.homeBase;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => Container(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.84,
        ),
        decoration: BoxDecoration(
          color: palette.chromeBg,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(
            top: BorderSide(color: palette.accentGold.withValues(alpha: 0.25)),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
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
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Timeline Window & Settings',
                          style: TextStyle(
                            color: palette.chromeTextPrimary,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${dataset.sourceName} · ${dataset.detectedFormat}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.chromeTextSecondary,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (state.isCachedLocal)
                    TextButton.icon(
                      onPressed: () {
                        Navigator.pop(ctx);
                        cubit.clearSavedDataAndReset();
                      },
                      icon: Icon(
                        Icons.delete_outline_rounded,
                        size: 16,
                        color: palette.coralFlight,
                      ),
                      label: Text(
                        'Clear Data',
                        style: TextStyle(
                          color: palette.coralFlight,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),

              // Compact row: Custom Date Range + Home Base Override
              Row(
                children: [
                  Expanded(
                    child: _SheetActionChip(
                      icon: Icons.date_range_rounded,
                      label: state.hasCustomDateRange
                          ? state.windowLabel
                          : 'Custom Dates',
                      active: state.hasCustomDateRange,
                      palette: palette,
                      onTap: () {
                        Navigator.pop(ctx);
                        _pickCustomDateRange(context, state);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _SheetActionChip(
                      icon: Icons.home_outlined,
                      label: activeHome?.cityName ?? 'Home Base',
                      active: state.homeBaseOverride != null,
                      palette: palette,
                      onTap: () {
                        Navigator.pop(ctx);
                        _showHomeBasePicker(context, palette);
                      },
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    _YearOptionTile(
                      label: 'All Time',
                      bundle: dataset.bundleFor(null),
                      selected:
                          !state.hasCustomDateRange &&
                          state.selectedYear == null,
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
                        selected:
                            !state.hasCustomDateRange &&
                            state.selectedYear == year,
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
                  // RepaintBoundary wraps ONLY the pure 3-tier Reel stage (never export HUD!)
                  RepaintBoundary(
                    key: _stageBoundaryKey,
                    child: Container(
                      color: palette.chromeBg,
                      child: Column(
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
                              onOpenExportSheet: () =>
                                  _showExportAndShareSheet(context, palette),
                            ),
                          Expanded(
                            child: GestureDetector(
                              onTap: () {
                                if (state.cleanRecordMode &&
                                    !state.isExporting) {
                                  cubit.toggleCleanRecordMode();
                                }
                              },
                              child: AtlasConquestMap(
                                state: state,
                                geoIndex: cubit.geoIndex,
                                palette: palette,
                                onTapDistanceUnit: state.isExporting
                                    ? null
                                    : cubit.toggleDistanceUnit,
                              ),
                            ),
                          ),
                          if (isReady)
                            DynamicModeFooter(
                              state: state,
                              palette: palette,
                              onTogglePlayPause: cubit.togglePlayPause,
                              onReplay: cubit.replay,
                              onSkipToEnd: cubit.jumpToSummaryState,
                              onCycleSpeed: cubit.cycleSpeed,
                              onToggleFollow: cubit.toggleFollowCamera,
                              onJumpToTrip: cubit.jumpToTrip,
                              onOpenPassport: () =>
                                  _showTerritoryPassport(context, palette),
                            ),
                        ],
                      ),
                    ),
                  ),

                  // Celebratory Export Reel / Share CTA pill when replay finishes
                  // (placed outside RepaintBoundary so it never bakes into exports!)
                  if (isReady &&
                      state.isFinished &&
                      !state.cleanRecordMode &&
                      !state.isExporting)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: MediaQuery.paddingOf(context).bottom + 158,
                      child: Center(
                        child: FilledButton.icon(
                          onPressed: () =>
                              _showExportAndShareSheet(context, palette),
                          icon: const Icon(
                            Icons.movie_creation_outlined,
                            size: 18,
                          ),
                          label: const Text('Export Reel / Share'),
                          style: FilledButton.styleFrom(
                            backgroundColor: palette.accentGold,
                            foregroundColor: palette.chromeBg,
                            elevation: 6,
                            shadowColor: Colors.black.withValues(alpha: 0.45),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 11,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                            ),
                            textStyle: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),

                  // Exit Clean Mode subtle hint chip (hidden during MP4 export)
                  if (isReady && state.cleanRecordMode && !state.isExporting)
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

                  // Non-intrusive Export Progress overlay (outside RepaintBoundary!)
                  if (state.isExporting)
                    Positioned(
                      left: 20,
                      right: 20,
                      bottom: MediaQuery.paddingOf(context).bottom + 24,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: palette.chromeBg.withValues(alpha: 0.96),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: palette.accentGold.withValues(alpha: 0.55),
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.45),
                              blurRadius: 18,
                            ),
                          ],
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.2,
                                    valueColor: AlwaysStoppedAnimation(
                                      palette.accentGold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    state.exportLabel,
                                    style: TextStyle(
                                      color: palette.chromeTextPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                TextButton(
                                  onPressed: () {
                                    getIt<IVideoExportService>().cancelExport();
                                  },
                                  style: TextButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  child: Text(
                                    'Cancel',
                                    style: TextStyle(
                                      color: palette.coralFlight,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: LinearProgressIndicator(
                                value: state.exportProgress,
                                minHeight: 4,
                                backgroundColor: palette.progressTrack,
                                valueColor: AlwaysStoppedAnimation(
                                  palette.accentGold,
                                ),
                              ),
                            ),
                          ],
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

class _HomeBasePickerSheet extends StatefulWidget {
  final AtlasPalette palette;

  const _HomeBasePickerSheet({required this.palette});

  @override
  State<_HomeBasePickerSheet> createState() => _HomeBasePickerSheetState();
}

class _HomeBasePickerSheetState extends State<_HomeBasePickerSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final cubit = context.read<TimelineCubit>();
    final hasOverride = cubit.state.homeBaseOverride != null;
    final List<OfflineCity> results = cubit.geoIndex.searchCities(
      _query,
      limit: 30,
    );

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.78,
      ),
      decoration: BoxDecoration(
        color: p.chromeBg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(
          top: BorderSide(color: p.accentGold.withValues(alpha: 0.3)),
        ),
      ),
      padding: EdgeInsets.fromLTRB(
        20,
        14,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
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
                  color: p.progressTrack,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Override Home Base',
                    style: TextStyle(
                      color: p.chromeTextPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                if (hasOverride)
                  TextButton(
                    onPressed: () {
                      cubit.clearHomeBaseOverride();
                      Navigator.pop(context);
                    },
                    child: Text(
                      'Reset Auto',
                      style: TextStyle(
                        color: p.accentGold,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              autofocus: true,
              style: TextStyle(color: p.chromeTextPrimary, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Search any city (e.g., Austin, Bengaluru, Tokyo)…',
                hintStyle: TextStyle(
                  color: p.chromeTextSecondary,
                  fontSize: 13.5,
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: p.accentGold,
                  size: 20,
                ),
                filled: true,
                fillColor: p.chromeSurface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: results.length,
                separatorBuilder: (_, _) => Divider(
                  height: 1,
                  color: Colors.white.withValues(alpha: 0.06),
                ),
                itemBuilder: (ctx, i) {
                  final city = results[i];
                  final sub = [
                    if (city.stateName.isNotEmpty) city.stateName,
                    if (city.iso2.isNotEmpty) city.iso2,
                  ].join(' · ');
                  return ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                    leading: Icon(
                      Icons.location_city_rounded,
                      color: p.accentGold,
                      size: 18,
                    ),
                    title: Text(
                      city.name,
                      style: TextStyle(
                        color: p.chromeTextPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: sub.isNotEmpty
                        ? Text(
                            sub,
                            style: TextStyle(
                              color: p.chromeTextSecondary,
                              fontSize: 12,
                            ),
                          )
                        : null,
                    onTap: () {
                      cubit.setHomeBaseFromCity(city);
                      Navigator.pop(ctx);
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ExportActionTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final bool highlighted;
  final AtlasPalette palette;
  final VoidCallback onTap;

  const _ExportActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.highlighted,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: highlighted
              ? palette.accentGold.withValues(alpha: 0.16)
              : palette.chromeSurface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: highlighted
                ? palette.accentGold.withValues(alpha: 0.6)
                : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: highlighted ? palette.accentGold : palette.chromeBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                color: highlighted ? palette.chromeBg : palette.accentGold,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      color: palette.chromeTextPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: palette.chromeTextSecondary,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: palette.chromeTextSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetActionChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final AtlasPalette palette;
  final VoidCallback onTap;

  const _SheetActionChip({
    required this.icon,
    required this.label,
    required this.active,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: active
              ? palette.accentGold.withValues(alpha: 0.16)
              : palette.chromeSurface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: active
                ? palette.accentGold
                : Colors.white.withValues(alpha: 0.08),
          ),
        ),
        child: Row(
          children: [
            Icon(icon, size: 16, color: palette.accentGold),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.chromeTextPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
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
