import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../cubit/timeline_state.dart';
import '../models/travel_mode.dart';

/// Bottom Editorial footer featuring:
/// 1. Dynamic transport mode counters (✈️ flights, 🚗 drives, 🏍️ rides, 🚆 trains,
///    🚌 buses, ⛴️ ferries, 🧳 trips) determined directly from the uploaded JSON!
/// 2. Segmented golden trip progress bar (tap any dash to jump to that trip).
/// 3. Optional subtle playback toolbar (hidden automatically in Clean Reel Mode).
class DynamicModeFooter extends StatelessWidget {
  final TimelineState state;
  final AtlasPalette palette;
  final VoidCallback onTogglePlayPause;
  final VoidCallback onReplay;
  final VoidCallback onSkipToEnd;
  final VoidCallback onCycleSpeed;
  final VoidCallback onToggleFollow;
  final ValueChanged<int> onJumpToTrip;
  final VoidCallback onOpenPassport;

  const DynamicModeFooter({
    super.key,
    required this.state,
    required this.palette,
    required this.onTogglePlayPause,
    required this.onReplay,
    required this.onSkipToEnd,
    required this.onCycleSpeed,
    required this.onToggleFollow,
    required this.onJumpToTrip,
    required this.onOpenPassport,
  });

  @override
  Widget build(BuildContext context) {
    final bundle = state.activeBundle;
    final liveCounts = state.liveModeCounts;

    // Decide which transport modes to show based on what actually exists in the
    // selected year's JSON! Always include flights & drives if present, plus any
    // other modes like motorcycling, train, bus, ferry.
    final availableModes = <TravelMode>[];
    if (bundle != null) {
      final nonZero = bundle.totalModeCounts.entries
          .where(
            (e) =>
                e.value > 0 &&
                e.key != TravelMode.walk &&
                e.key != TravelMode.other,
          )
          .toList()
        ..sort((a, b) {
          // Flights and drives come first when present, then by count descending
          final pa = a.key.displayPriority;
          final pb = b.key.displayPriority;
          if (pa <= 1 && pb <= 1) return pa.compareTo(pb);
          if (pa <= 1) return -1;
          if (pb <= 1) return 1;
          return b.value.compareTo(a.value);
        });
      availableModes.addAll(nonZero.take(3).map((e) => e.key));
    }

    // Ensure at least flights & drives show cleanly on intro frame if empty
    if (availableModes.isEmpty) {
      availableModes.addAll(const [TravelMode.flight, TravelMode.drive]);
    }

    return Container(
      width: double.infinity,
      color: palette.chromeBg,
      padding: EdgeInsets.only(
        top: 14,
        left: 16,
        right: 16,
        bottom: MediaQuery.paddingOf(context).bottom + 14,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Dynamic Transport Mode Counters Row
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (final mode in availableModes) ...[
                  _CounterStat(
                    icon: mode.icon,
                    iconColor: mode.colorFor(palette),
                    count: liveCounts[mode] ?? 0,
                    label: mode.pluralLabel(liveCounts[mode] ?? 0),
                    palette: palette,
                    rotateFlight: mode == TravelMode.flight,
                  ),
                  const SizedBox(width: 18),
                ],
                _CounterStat(
                  icon: Icons.luggage_rounded,
                  iconColor: palette.tripBagTint,
                  count: state.liveTripCount,
                  label: state.liveTripCount == 1 ? 'trip' : 'trips',
                  palette: palette,
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Segmented Story Progress Bar (1 dash per trip, golden fill)
          _SegmentedTripBar(
            totalTrips: state.trips.length,
            currentTripIndex: state.isIntroPhase ? -1 : state.currentTripIndex,
            currentTripProgress: state.currentTripProgress,
            isFinished: state.isFinished,
            palette: palette,
            onTapSegment: onJumpToTrip,
          ),

          // Compact playback controls (hidden in Clean Reel Mode)
          if (!state.cleanRecordMode && state.trips.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                // Tappable conquered territories pill (opens Passport / Edit sheet)
                InkWell(
                  onTap: onOpenPassport,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: palette.chromeSurface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: palette.accentGold.withValues(alpha: 0.28),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.public_rounded,
                          size: 14,
                          color: palette.accentGold,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          '${state.unlockedStateIds.length} states · '
                          '${state.unlockedCountryIds.length} countries',
                          style: TextStyle(
                            color: palette.chromeTextPrimary,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.tune_rounded,
                          size: 12.5,
                          color: palette.accentGold,
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                // Follow Camera toggle
                _MiniControlBtn(
                  icon: state.followCamera
                      ? Icons.my_location_rounded
                      : Icons.zoom_out_map_rounded,
                  tooltip: state.followCamera ? 'Auto-Follow On' : 'Free Map',
                  active: state.followCamera,
                  palette: palette,
                  onTap: onToggleFollow,
                ),
                const SizedBox(width: 6),
                // Speed button (1x / 2x / 4x)
                InkWell(
                  onTap: onCycleSpeed,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: palette.chromeSurface,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      '${state.speedMultiplier.toStringAsFixed(0)}x',
                      style: TextStyle(
                        color: palette.accentGold,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                // Replay button
                _MiniControlBtn(
                  icon: Icons.replay_rounded,
                  tooltip: 'Replay from start',
                  palette: palette,
                  onTap: onReplay,
                ),
                const SizedBox(width: 5),
                // Skip straight to full conquered map (no need to wait for replay!)
                _MiniControlBtn(
                  icon: Icons.skip_next_rounded,
                  tooltip: 'Show Full Conquered Map',
                  active: state.isFinished,
                  palette: palette,
                  onTap: onSkipToEnd,
                ),
                const SizedBox(width: 5),
                // Play / Pause primary pill
                InkWell(
                  onTap: onTogglePlayPause,
                  borderRadius: BorderRadius.circular(16),
                  child: Container(
                    width: 34,
                    height: 30,
                    decoration: BoxDecoration(
                      color: palette.accentGold,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      state.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 20,
                      color: palette.chromeBg,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CounterStat extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final int count;
  final String label;
  final AtlasPalette palette;
  final bool rotateFlight;

  const _CounterStat({
    required this.icon,
    required this.iconColor,
    required this.count,
    required this.label,
    required this.palette,
    this.rotateFlight = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Transform.rotate(
          angle: rotateFlight ? 1.5708 : 0.0, // Point airplane horizontally like screenshot
          child: Icon(icon, size: 22, color: iconColor),
        ),
        const SizedBox(width: 6),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          transitionBuilder: (child, anim) =>
              ScaleTransition(scale: anim, child: child),
          child: Text(
            '$count',
            key: ValueKey(count),
            style: TextStyle(
              color: palette.chromeTextPrimary,
              fontSize: 21,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(
            color: palette.chromeTextSecondary,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _SegmentedTripBar extends StatelessWidget {
  final int totalTrips;
  final int currentTripIndex;
  final double currentTripProgress;
  final bool isFinished;
  final AtlasPalette palette;
  final ValueChanged<int> onTapSegment;

  const _SegmentedTripBar({
    required this.totalTrips,
    required this.currentTripIndex,
    required this.currentTripProgress,
    required this.isFinished,
    required this.palette,
    required this.onTapSegment,
  });

  @override
  Widget build(BuildContext context) {
    if (totalTrips <= 0) {
      return Container(
        height: 4.5,
        decoration: BoxDecoration(
          color: palette.progressTrack,
          borderRadius: BorderRadius.circular(3),
        ),
      );
    }

    // Keep segments crisp even when All-Time has 30+ trips
    final displayCount = totalTrips.clamp(1, 20);

    return Row(
      children: List.generate(displayCount, (idx) {
        final mappedTrip = totalTrips <= displayCount
            ? idx
            : ((idx / displayCount) * totalTrips).floor();
        final nextMappedTrip = totalTrips <= displayCount
            ? idx + 1
            : (((idx + 1) / displayCount) * totalTrips).floor();

        double fill = 0.0;
        if (isFinished) {
          fill = 1.0;
        } else if (currentTripIndex >= nextMappedTrip) {
          fill = 1.0;
        } else if (currentTripIndex >= mappedTrip) {
          if (totalTrips <= displayCount) {
            fill = currentTripProgress;
          } else {
            final span = (nextMappedTrip - mappedTrip).clamp(1, totalTrips);
            fill =
                ((currentTripIndex - mappedTrip) + currentTripProgress) / span;
          }
        }

        return Expanded(
          child: GestureDetector(
            onTap: () => onTapSegment(mappedTrip),
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: EdgeInsets.only(
                right: idx == displayCount - 1 ? 0 : 4,
                top: 4,
                bottom: 4,
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: SizedBox(
                  height: 4.5,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(color: palette.progressTrack),
                      FractionallySizedBox(
                        alignment: Alignment.centerLeft,
                        widthFactor: fill.clamp(0.0, 1.0),
                        child: Container(color: palette.accentGold),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

class _MiniControlBtn extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool active;
  final AtlasPalette palette;
  final VoidCallback onTap;

  const _MiniControlBtn({
    required this.icon,
    required this.tooltip,
    this.active = false,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: active
                ? palette.accentGold.withValues(alpha: 0.18)
                : palette.chromeSurface,
            borderRadius: BorderRadius.circular(14),
            border: active
                ? Border.all(color: palette.accentGold.withValues(alpha: 0.5))
                : null,
          ),
          child: Icon(
            icon,
            size: 16,
            color: active ? palette.accentGold : palette.chromeTextPrimary,
          ),
        ),
      ),
    );
  }
}
