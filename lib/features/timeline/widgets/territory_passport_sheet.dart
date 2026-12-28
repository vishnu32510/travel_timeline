import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/theme/app_theme.dart';
import '../cubit/timeline_cubit.dart';
import '../cubit/timeline_state.dart';
import '../data/geo_territory_index.dart';
import '../models/geo_territory.dart';

/// Interactive Territory Passport sheet showing:
/// - % of World conquered (out of 195 countries)
/// - Home Country state progress (e.g., 14 / 50 US States · 28%)
/// - 1-tap toggle chips to hide/restore any GPS or border-crossing mistakes
class TerritoryPassportSheet extends StatelessWidget {
  final GeoTerritoryIndex geoIndex;
  final AtlasPalette palette;

  const TerritoryPassportSheet({
    super.key,
    required this.geoIndex,
    required this.palette,
  });

  static const int _totalWorldCountries = 195;

  String _flagEmoji(String iso2) {
    final code = iso2.toUpperCase();
    if (code.length != 2) return '🌍';
    final a = code.codeUnitAt(0);
    final b = code.codeUnitAt(1);
    if (a < 65 || a > 90 || b < 65 || b > 90) return '🌍';
    return String.fromCharCodes([0x1F1E6 + (a - 65), 0x1F1E6 + (b - 65)]);
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<TimelineCubit, TimelineState>(
      builder: (context, state) {
        final cubit = context.read<TimelineCubit>();
        final bundle = state.activeBundle;
        if (bundle == null) return const SizedBox.shrink();

        final countries = bundle.allCountryIds
            .map(geoIndex.countryById)
            .whereType<GeoTerritory>()
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));

        final states = bundle.allStateIds
            .map(geoIndex.stateById)
            .whereType<GeoTerritory>()
            .toList()
          ..sort((a, b) {
            final cmp = a.countryName.compareTo(b.countryName);
            return cmp != 0 ? cmp : a.name.compareTo(b.name);
          });

        final excluded = state.excludedTerritoryIds;
        final activeCountries = countries
            .where((c) => !excluded.contains(c.id))
            .toList();
        final activeStates = states
            .where((s) => !excluded.contains(s.id))
            .toList();

        final worldPct = (activeCountries.length / _totalWorldCountries * 100)
            .clamp(0.0, 100.0);

        // Compute Home Country state progress (e.g., "14 / 50 US States")
        final homeIso = (bundle.homeBase.countryIso2 ?? '').toUpperCase();
        final homeCountryTotalStates = homeIso.isNotEmpty
            ? geoIndex.totalStatesForCountry(homeIso)
            : 0;
        final homeCountryActiveStates = homeIso.isNotEmpty
            ? activeStates.where((s) => s.iso2.toUpperCase() == homeIso).length
            : 0;
        final homePct = homeCountryTotalStates > 0
            ? (homeCountryActiveStates / homeCountryTotalStates * 100).clamp(
                0.0,
                100.0,
              )
            : 0.0;

        return Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.84,
          ),
          decoration: BoxDecoration(
            color: palette.chromeBg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border(
              top: BorderSide(color: palette.accentGold.withValues(alpha: 0.3)),
            ),
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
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
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Travel Passport',
                            style: TextStyle(
                              color: palette.chromeTextPrimary,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Tap any chip to hide or restore border & layover mistakes',
                            style: TextStyle(
                              color: palette.chromeTextSecondary,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (excluded.isNotEmpty)
                      TextButton(
                        onPressed: cubit.restoreAllExcludedTerritories,
                        child: Text(
                          'Restore all',
                          style: TextStyle(
                            color: palette.accentGold,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                  ],
                ),

                const SizedBox(height: 14),

                // World & Home Country Conquest Progress Cards
                Row(
                  children: [
                    Expanded(
                      child: _ProgressStatCard(
                        title: 'World Conquered',
                        value: '${worldPct.toStringAsFixed(1)}%',
                        subtitle:
                            '${activeCountries.length} / $_totalWorldCountries countries',
                        progress: worldPct / 100.0,
                        palette: palette,
                      ),
                    ),
                    if (homeCountryTotalStates > 0) ...[
                      const SizedBox(width: 10),
                      Expanded(
                        child: _ProgressStatCard(
                          title: '${_flagEmoji(homeIso)} $homeIso States',
                          value: '${homePct.toStringAsFixed(0)}%',
                          subtitle:
                              '$homeCountryActiveStates / $homeCountryTotalStates unlocked',
                          progress: homePct / 100.0,
                          palette: palette,
                        ),
                      ),
                    ],
                  ],
                ),

                const SizedBox(height: 16),

                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      if (countries.isNotEmpty) ...[
                        _SectionHeader(
                          title:
                              'COUNTRIES (${activeCountries.length}/${countries.length})',
                          palette: palette,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: countries.map((c) {
                            final isExcluded = excluded.contains(c.id);
                            return _TerritoryToggleChip(
                              leading: _flagEmoji(c.iso2),
                              label: c.name,
                              isExcluded: isExcluded,
                              palette: palette,
                              onTap: () => cubit.toggleExcludeCountry(c.id),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 18),
                      ],
                      if (states.isNotEmpty) ...[
                        _SectionHeader(
                          title:
                              'STATES & PROVINCES (${activeStates.length}/${states.length})',
                          palette: palette,
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: states.map((s) {
                            final isExcluded = excluded.contains(s.id);
                            return _TerritoryToggleChip(
                              leading: _flagEmoji(s.iso2),
                              label: s.name,
                              isExcluded: isExcluded,
                              palette: palette,
                              onTap: () => cubit.toggleExcludeState(s.id),
                            );
                          }).toList(),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ProgressStatCard extends StatelessWidget {
  final String title;
  final String value;
  final String subtitle;
  final double progress;
  final AtlasPalette palette;

  const _ProgressStatCard({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.progress,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.chromeSurface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: palette.accentGold.withValues(alpha: 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: palette.chromeTextSecondary,
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              color: palette.accentGold,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: palette.chromeTextSecondary,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: progress.clamp(0.0, 1.0),
              minHeight: 4,
              backgroundColor: palette.progressTrack,
              valueColor: AlwaysStoppedAnimation(palette.accentGold),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  final AtlasPalette palette;

  const _SectionHeader({required this.title, required this.palette});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        color: palette.accentGold,
        fontSize: 11.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.0,
      ),
    );
  }
}

class _TerritoryToggleChip extends StatelessWidget {
  final String leading;
  final String label;
  final bool isExcluded;
  final AtlasPalette palette;
  final VoidCallback onTap;

  const _TerritoryToggleChip({
    required this.leading,
    required this.label,
    required this.isExcluded,
    required this.palette,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: isExcluded
              ? palette.chromeSurface.withValues(alpha: 0.45)
              : palette.accentGold.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isExcluded
                ? Colors.white.withValues(alpha: 0.08)
                : palette.accentGold.withValues(alpha: 0.55),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Opacity(
              opacity: isExcluded ? 0.35 : 1.0,
              child: Text(leading, style: const TextStyle(fontSize: 14)),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isExcluded
                    ? palette.chromeTextSecondary
                    : palette.chromeTextPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                decoration: isExcluded ? TextDecoration.lineThrough : null,
              ),
            ),
            const SizedBox(width: 6),
            Icon(
              isExcluded
                  ? Icons.add_circle_outline_rounded
                  : Icons.close_rounded,
              size: 15,
              color: isExcluded
                  ? palette.chromeTextSecondary
                  : palette.accentGold,
            ),
          ],
        ),
      ),
    );
  }
}
