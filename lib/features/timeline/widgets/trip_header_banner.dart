import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../cubit/timeline_state.dart';

/// Top dark teal Editorial banner matching the reference screenshots:
/// - Intro: "My 2026 on the map" / "Home base · St. Cloud, Minnesota"
/// - Active trip: "Trip 2 of 14" (gold) / "Tucson" (bold) / "MSP → Tucson · 2,087 km"
class TripHeaderBanner extends StatelessWidget {
  final TimelineState state;
  final AtlasPalette palette;
  final VoidCallback onTapYearSelector;
  final VoidCallback onToggleTheme;
  final VoidCallback onUploadNew;
  final VoidCallback onToggleCleanMode;

  const TripHeaderBanner({
    super.key,
    required this.state,
    required this.palette,
    required this.onTapYearSelector,
    required this.onToggleTheme,
    required this.onUploadNew,
    required this.onToggleCleanMode,
  });

  @override
  Widget build(BuildContext context) {
    final bundle = state.activeBundle;
    final trip = state.activeTrip;
    final totalTrips = state.trips.length;

    return Container(
      width: double.infinity,
      color: palette.chromeBg,
      padding: EdgeInsets.only(
        top: MediaQuery.paddingOf(context).top + 8,
        left: 16,
        right: 16,
        bottom: 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top utility row (hidden in Clean Record Mode for spotless Reels!)
          if (!state.cleanRecordMode)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  // Year selector pill
                  if (bundle != null)
                    _YearPill(
                      label: state.selectedYear == null
                          ? 'All Time'
                          : '${state.selectedYear}',
                      palette: palette,
                      onTap: onTapYearSelector,
                    ),
                  const Spacer(),
                  _HeaderIconButton(
                    icon: Icons.upload_file_rounded,
                    tooltip: 'Upload Timeline JSON',
                    palette: palette,
                    onTap: onUploadNew,
                  ),
                  const SizedBox(width: 6),
                  _HeaderIconButton(
                    icon: Icons.palette_outlined,
                    tooltip: 'Switch Atlas Style',
                    palette: palette,
                    onTap: onToggleTheme,
                  ),
                  const SizedBox(width: 6),
                  _HeaderIconButton(
                    icon: Icons.videocam_outlined,
                    tooltip: 'Clean Reel Mode',
                    palette: palette,
                    onTap: onToggleCleanMode,
                  ),
                ],
              ),
            )
          else
            const SizedBox(height: 10),

          // Main editorial headline
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 280),
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.08),
                  end: Offset.zero,
                ).animate(anim),
                child: child,
              ),
            ),
            child: _buildTitleBlock(bundle, trip, totalTrips),
          ),
        ],
      ),
    );
  }

  Widget _buildTitleBlock(
    dynamic bundle,
    dynamic trip,
    int totalTrips,
  ) {
    if (bundle == null) {
      return const SizedBox(height: 68);
    }

    if (state.isIntroPhase || trip == null) {
      return Column(
        key: ValueKey('intro_${state.selectedYear}'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            bundle.title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.chromeTextPrimary,
              fontSize: 28,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.5,
              height: 1.15,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Home base  ·  ${bundle.homeBase.subtitle}',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: palette.chromeTextSecondary,
              fontSize: 14,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      );
    }

    if (state.isFinished) {
      final countries = state.unlockedCountryIds.length;
      final statesCount = state.unlockedStateIds.length;
      return Column(
        key: const ValueKey('finished_summary'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            state.selectedYear == null
                ? 'JOURNEY COMPLETE'
                : '${state.selectedYear} CONQUERED',
            style: TextStyle(
              color: palette.accentGold,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '$statesCount ${statesCount == 1 ? 'State' : 'States'} · '
            '$countries ${countries == 1 ? 'Country' : 'Countries'}',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.chromeTextPrimary,
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Home base  ·  ${bundle.homeBase.subtitle}',
            style: TextStyle(
              color: palette.chromeTextSecondary,
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      );
    }

    final leg = state.activeLeg;
    final routeSubtitle = leg != null
        ? '${leg.displayOrigin} → ${leg.displayDestination} · ${_formatKm(leg.distanceKm)}'
        : trip.subtitle;
    final headlineTitle = leg != null && leg.endLabel.isNotEmpty
        ? leg.endLabel
        : trip.destinationTitle;

    return Column(
      key: ValueKey('trip_${trip.index}_${state.currentLegIndex}'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Trip ${trip.index + 1} of $totalTrips',
          style: TextStyle(
            color: palette.accentGold,
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.2,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          headlineTitle,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: palette.chromeTextPrimary,
            fontSize: 28,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            height: 1.15,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          routeSubtitle,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: palette.chromeTextSecondary,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  static String _formatKm(double km) {
    final rounded = km.round();
    final str = rounded.toString();
    final buf = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) buf.write(',');
      buf.write(str[i]);
    }
    return '${buf.toString()} km';
  }
}

class _YearPill extends StatelessWidget {
  final String label;
  final AtlasPalette palette;
  final VoidCallback onTap;

  const _YearPill({
    required this.label,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: palette.chromeSurface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: palette.accentGold.withValues(alpha: 0.35),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.calendar_today_rounded,
              size: 13,
              color: palette.accentGold,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: palette.chromeTextPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: palette.chromeTextSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final AtlasPalette palette;
  final VoidCallback onTap;

  const _HeaderIconButton({
    required this.icon,
    required this.tooltip,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: palette.chromeSurface,
            shape: BoxShape.circle,
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.08),
            ),
          ),
          child: Icon(icon, size: 17, color: palette.chromeTextPrimary),
        ),
      ),
    );
  }
}
