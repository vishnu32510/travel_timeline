import 'package:code_store_theme/code_store_theme.dart';
import 'package:flutter/material.dart';

/// Editorial Atlas palette matching the warm vintage map + deep teal chrome,
/// plus a Midnight Cartography dark variant.
class AtlasPalette {
  final Color chromeBg;
  final Color chromeSurface;
  final Color chromeTextPrimary;
  final Color chromeTextSecondary;
  final Color ocean;
  final Color landMuted;
  final Color landFocus;
  final Color landBorder;
  final Color stateConquered;
  final Color stateConqueredBorder;
  final Color stateFlash;
  final Color countryConquered;
  final Color flightRoute;
  final Color flightGhost;
  final Color groundRoute;
  final Color homePinBg;
  final Color waypointPillBg;
  final Color distancePillBg;
  final Color accentGold;
  final Color coralFlight;
  final Color carTint;
  final Color motorcycleTint;
  final Color trainTint;
  final Color busTint;
  final Color ferryTint;
  final Color tripBagTint;
  final Color progressTrack;

  const AtlasPalette({
    required this.chromeBg,
    required this.chromeSurface,
    required this.chromeTextPrimary,
    required this.chromeTextSecondary,
    required this.ocean,
    required this.landMuted,
    required this.landFocus,
    required this.landBorder,
    required this.stateConquered,
    required this.stateConqueredBorder,
    required this.stateFlash,
    required this.countryConquered,
    required this.flightRoute,
    required this.flightGhost,
    required this.groundRoute,
    required this.homePinBg,
    required this.waypointPillBg,
    required this.distancePillBg,
    required this.accentGold,
    required this.coralFlight,
    required this.carTint,
    required this.motorcycleTint,
    required this.trainTint,
    required this.busTint,
    required this.ferryTint,
    required this.tripBagTint,
    required this.progressTrack,
  });

  /// Default Editorial Atlas look (deep slate-teal frame, cream map, golden unlocks).
  static const AtlasPalette editorial = AtlasPalette(
    chromeBg: Color(0xFF0E2329),
    chromeSurface: Color(0xFF15323A),
    chromeTextPrimary: Color(0xFFF8FAFC),
    chromeTextSecondary: Color(0xFF91A9AE),
    ocean: Color(0xFF194B57),
    landMuted: Color(0xFF9EB0A8),
    landFocus: Color(0xFFFAF3E3),
    landBorder: Color(0xFFCBBFA8),
    stateConquered: Color(0xFFE9C46A),
    stateConqueredBorder: Color(0xFFC89B3C),
    stateFlash: Color(0xFFF4D58D),
    countryConquered: Color(0xFFE0BA63),
    flightRoute: Color(0xFFA8382B),
    flightGhost: Color(0xFFD2C5B0),
    groundRoute: Color(0xFF28343B),
    homePinBg: Color(0xFFAE352A),
    waypointPillBg: Color(0xFF7B878B),
    distancePillBg: Color(0xFF0F252B),
    accentGold: Color(0xFFE8C468),
    coralFlight: Color(0xFFEA7A6A),
    carTint: Color(0xFF9FB0B6),
    motorcycleTint: Color(0xFFF0A26A),
    trainTint: Color(0xFF77C8B5),
    busTint: Color(0xFFE7C268),
    ferryTint: Color(0xFF6CB5E3),
    tripBagTint: Color(0xFF8EA7E9),
    progressTrack: Color(0xFF233D45),
  );

  /// Midnight Dark Cartography variant (deep navy ocean, slate land, luminous gold/cyan).
  static const AtlasPalette midnight = AtlasPalette(
    chromeBg: Color(0xFF070D14),
    chromeSurface: Color(0xFF101B29),
    chromeTextPrimary: Color(0xFFF8FAFC),
    chromeTextSecondary: Color(0xFF8BA0B7),
    ocean: Color(0xFF0A1422),
    landMuted: Color(0xFF182436),
    landFocus: Color(0xFF22324A),
    landBorder: Color(0xFF334763),
    stateConquered: Color(0xFFE8B949),
    stateConqueredBorder: Color(0xFFFFD873),
    stateFlash: Color(0xFFFFE7A3),
    countryConquered: Color(0xFFCA9833),
    flightRoute: Color(0xFFFF6B5B),
    flightGhost: Color(0xFF475B75),
    groundRoute: Color(0xFF38BDF8),
    homePinBg: Color(0xFFDC3D30),
    waypointPillBg: Color(0xFF2E4057),
    distancePillBg: Color(0xFF09131F),
    accentGold: Color(0xFFF2C96B),
    coralFlight: Color(0xFFFF7A6B),
    carTint: Color(0xFF38BDF8),
    motorcycleTint: Color(0xFFFB923C),
    trainTint: Color(0xFF34D399),
    busTint: Color(0xFFFBBF24),
    ferryTint: Color(0xFF60A5FA),
    tripBagTint: Color(0xFFA5B4FC),
    progressTrack: Color(0xFF1E2D40),
  );
}

class TravelTimelineTheme {
  TravelTimelineTheme._();

  static const String editorialId = 'atlas_editorial';
  static const String midnightId = 'atlas_midnight';

  static AtlasPalette paletteFor(String themeId) {
    return themeId == midnightId
        ? AtlasPalette.midnight
        : AtlasPalette.editorial;
  }

  static AppThemeConfig get editorial => AppThemeConfig(
    id: editorialId,
    name: 'Editorial Atlas',
    icon: Icons.map_rounded,
    themeMode: ThemeMode.dark,
    themeData: _buildThemeData(AtlasPalette.editorial),
  );

  static AppThemeConfig get midnight => AppThemeConfig(
    id: midnightId,
    name: 'Midnight Atlas',
    icon: Icons.nights_stay_rounded,
    themeMode: ThemeMode.dark,
    themeData: _buildThemeData(AtlasPalette.midnight),
  );

  static List<AppThemeConfig> get themes => [editorial, midnight];

  static ThemeData _buildThemeData(AtlasPalette p) {
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: p.chromeBg,
      colorScheme: ColorScheme.dark(
        primary: p.accentGold,
        onPrimary: p.chromeBg,
        secondary: p.coralFlight,
        onSecondary: Colors.white,
        surface: p.chromeSurface,
        onSurface: p.chromeTextPrimary,
        onSurfaceVariant: p.chromeTextSecondary,
        outline: p.progressTrack,
      ),
      cardTheme: CardThemeData(
        color: p.chromeSurface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accentGold,
          foregroundColor: p.chromeBg,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
