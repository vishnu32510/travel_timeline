import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../cubit/timeline_state.dart';
import '../models/travel_trip.dart';

/// Top dark teal Editorial banner matching the reference screenshots:
/// - Intro: "My 2026 on the map" / "Home base · St. Cloud, Minnesota"
/// - Active trip: "Trip 2 of 14 · Jan 2026" (gold) / "Tucson" (bold) / "MSP → Tucson · 2,087 km"
class TripHeaderBanner extends StatelessWidget {
  final TimelineState state;
  final AtlasPalette palette;
  final VoidCallback onTapYearSelector;
  final VoidCallback onToggleTheme;
  final VoidCallback onUploadNew;
  final VoidCallback onToggleCleanMode;
  final VoidCallback onOpenExportSheet;

  const TripHeaderBanner({
    super.key,
    required this.state,
    required this.palette,
    required this.onTapYearSelector,
    required this.onToggleTheme,
    required this.onUploadNew,
    required this.onToggleCleanMode,
    required this.onOpenExportSheet,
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
          // Top utility row (hidden in Clean Reel Mode & during MP4 export!)
          if (!state.cleanRecordMode)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  if (bundle != null)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 138),
                      child: _YearPill(
                        label: state.windowLabel,
                        palette: palette,
                        onTap: onTapYearSelector,
                      ),
                    ),
                  const Spacer(),
                  _ExportPillButton(
                    palette: palette,
                    onTap: onOpenExportSheet,
                  ),
                  const SizedBox(width: 5),
                  _HeaderIconButton(
                    icon: Icons.upload_file_rounded,
                    tooltip: 'Upload Timeline JSON',
                    palette: palette,
                    onTap: onUploadNew,
                  ),
                  const SizedBox(width: 4),
                  _HeaderIconButton(
                    icon: Icons.palette_outlined,
                    tooltip: 'Switch Atlas Style',
                    palette: palette,
                    onTap: onToggleTheme,
                  ),
                  const SizedBox(width: 4),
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
            duration: const Duration(milliseconds: 260),
            transitionBuilder: (child, anim) => FadeTransition(
              opacity: anim,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.06),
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
    TimelineYearBundle? bundle,
    TravelTrip? trip,
    int totalTrips,
  ) {
    if (bundle == null) {
      return const SizedBox(height: 68);
    }

    if (state.isIntroPhase || trip == null) {
      final introTitle = state.hasCustomDateRange
          ? state.windowLabel
          : bundle.title;
      return Column(
        key: ValueKey('intro_${state.windowLabel}_${bundle.homeBase.cityName}'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            introTitle,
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
      final bannerTag = state.hasCustomDateRange
          ? state.windowLabel.toUpperCase()
          : (state.selectedYear == null
                ? 'JOURNEY COMPLETE'
                : '${state.selectedYear} CONQUERED');
      return Column(
        key: ValueKey('finished_${statesCount}_$countries'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            bannerTag,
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
        ? '${leg.displayOrigin} → ${leg.displayDestination} · ${state.formatDistance(leg.distanceKm)}'
        : '${trip.originLabel} → ${trip.destinationLabel} · ${state.formatDistance(trip.distanceKm)}';
    final headlineTitle = leg != null && leg.endLabel.isNotEmpty
        ? leg.endLabel
        : trip.destinationTitle;
    final dateStamp = DateFormat(
      'MMM yyyy',
    ).format((leg?.startTime ?? trip.startTime).toLocal());

    return Column(
      key: ValueKey(
        'trip_${trip.index}_${state.currentLegIndex}_${state.useMiles}',
      ),
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Trip ${trip.index + 1} of $totalTrips  ·  $dateStamp',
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
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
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
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.chromeTextPrimary,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 2),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 15,
              color: palette.chromeTextSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class _ExportPillButton extends StatelessWidget {
  final AtlasPalette palette;
  final VoidCallback onTap;

  const _ExportPillButton({
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Export MP4 Reel or Summary PNG',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          decoration: BoxDecoration(
            color: palette.accentGold,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.ios_share_rounded,
                size: 14,
                color: palette.chromeBg,
              ),
              const SizedBox(width: 5),
              Text(
                'Export',
                style: TextStyle(
                  color: palette.chromeBg,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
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
          child: Icon(
            icon,
            size: 17,
            color: palette.chromeTextPrimary,
          ),
        ),
      ),
    );
  }
}
