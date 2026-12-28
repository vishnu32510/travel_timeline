import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/theme/app_theme.dart';
import '../cubit/timeline_state.dart';
import '../data/geo_territory_index.dart';
import '../data/route_geometry.dart';
import '../models/geo_territory.dart';
import '../models/travel_mode.dart';
import '../models/travel_trip.dart';

/// Editorial Atlas conquest map:
/// - Pure offline vector polygons (deep teal ocean, sage neighbors, cream focus land,
///   golden conquered states/countries) — zero raster noise or API keys.
/// - Animated crimson dashed flight arcs & charcoal ground routes with rotating
///   vehicle icons (✈️ / 🚗 / 🏍️ / 🚆 / 🚌 / ⛴️).
/// - Home base pulsing beacon + crimson pill, airport/city pills, unlock toast,
///   and floating golden distance odometer pill.
class AtlasConquestMap extends StatefulWidget {
  final TimelineState state;
  final GeoTerritoryIndex geoIndex;
  final AtlasPalette palette;
  final VoidCallback? onTapDistanceUnit;

  const AtlasConquestMap({
    super.key,
    required this.state,
    required this.geoIndex,
    required this.palette,
    this.onTapDistanceUnit,
  });

  @override
  State<AtlasConquestMap> createState() => _AtlasConquestMapState();
}

class _AtlasConquestMapState extends State<AtlasConquestMap>
    with TickerProviderStateMixin {
  final MapController _mapController = MapController();
  late final AnimationController _cameraAnim;
  late final AnimationController _pulseAnim;

  LatLng _camFromCenter = const LatLng(39.5, -98.35);
  LatLng _camToCenter = const LatLng(39.5, -98.35);
  double _camFromZoom = 3.5;
  double _camToZoom = 3.5;

  String _lastCameraKey = '';
  bool _mapReady = false;

  // Cached state subset for countries relevant to the current dataset (fast 60fps!)
  String _cachedCountryIsoSig = '';
  List<GeoTerritory> _relevantStates = const [];

  @override
  void initState() {
    super.initState();
    _cameraAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 780),
    )..addListener(_onCameraTick);

    _pulseAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();
  }

  @override
  void dispose() {
    _cameraAnim.dispose();
    _pulseAnim.dispose();
    super.dispose();
  }

  void _onCameraTick() {
    if (!_mapReady) return;
    final t = Curves.easeInOutCubic.transform(_cameraAnim.value);
    final lat =
        _camFromCenter.latitude +
        (_camToCenter.latitude - _camFromCenter.latitude) * t;
    final lng =
        _camFromCenter.longitude +
        (_camToCenter.longitude - _camFromCenter.longitude) * t;
    final zoom = _camFromZoom + (_camToZoom - _camFromZoom) * t;
    try {
      _mapController.move(LatLng(lat, lng), zoom);
    } catch (_) {}
  }

  void _animateCameraTo(LatLng targetCenter, double targetZoom) {
    if (!_mapReady) return;
    try {
      final cur = _mapController.camera;
      _camFromCenter = cur.center;
      _camFromZoom = cur.zoom;
    } catch (_) {
      _camFromCenter = _camToCenter;
      _camFromZoom = _camToZoom;
    }
    _camToCenter = LatLng(
      targetCenter.latitude.clamp(-75.0, 75.0),
      targetCenter.longitude.clamp(-179.0, 179.0),
    );
    _camToZoom = targetZoom.clamp(1.6, 10.0);
    _cameraAnim.forward(from: 0.0);
  }

  void _syncCameraIfNeeded() {
    final s = widget.state;
    if (!_mapReady || !s.followCamera) return;
    final bundle = s.activeBundle;
    if (bundle == null) return;

    final String key;
    if (s.isIntroPhase) {
      key = 'intro_${s.selectedYear}_${bundle.homeBase.cityName}';
    } else if (s.isFinished) {
      key = 'finished_${s.selectedYear}';
    } else {
      // Re-focus & re-zoom smoothly whenever start/destination changes (every leg!)
      key = 'leg_${s.selectedYear}_${s.currentTripIndex}_${s.currentLegIndex}';
    }

    if (key == _lastCameraKey) return;
    _lastCameraKey = key;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _moveCameraForCurrentPhase(s, bundle);
    });
  }

  void _moveCameraForCurrentPhase(
    TimelineState s,
    TimelineYearBundle bundle,
  ) {
    // 1. Intro phase: frame home country / region like the "My 2026 on the map" screenshot
    if (s.isIntroPhase) {
      final homeCountry = bundle.homeBase.countryId != null
          ? widget.geoIndex.countryById(bundle.homeBase.countryId!)
          : null;
      if (homeCountry != null && homeCountry.iso2.toUpperCase() == 'US') {
        // Continental US framing matching screenshot
        _animateCameraTo(const LatLng(39.2, -96.5), 3.3);
        return;
      }
      if (homeCountry != null) {
        final span = GeoTerritoryIndex.spanDegrees(homeCountry.bbox);
        final zoom = _zoomForSpan(span).clamp(2.8, 5.8);
        _animateCameraTo(bundle.homeBase.location, zoom);
        return;
      }
      _animateCameraTo(bundle.homeBase.location, 4.2);
      return;
    }

    // 2. Finished: frame all trips in this year/bundle
    if (s.isFinished) {
      final pts = <LatLng>[bundle.homeBase.location];
      for (final trip in s.trips) {
        for (final leg in trip.legs) {
          pts.add(leg.start);
          pts.add(leg.end);
        }
      }
      _framePoints(pts, maxZoom: 5.5);
      return;
    }

    // 3. Active leg: dynamically re-center & re-zoom to fit the exact start -> destination leg!
    final leg = s.activeLeg;
    if (leg != null) {
      final pts = <LatLng>[leg.start, leg.end, ...leg.renderPoints];
      final maxZoom = leg.mode == TravelMode.flight ? 6.8 : 8.6;
      _framePoints(pts, maxZoom: maxZoom);
      return;
    }

    // Fallback to active trip endpoints
    final trip = s.activeTrip;
    if (trip == null) return;
    final pts = <LatLng>[];
    for (final l in trip.legs) {
      pts.add(l.start);
      pts.add(l.end);
    }
    _framePoints(pts, maxZoom: 6.8);
  }

  void _framePoints(List<LatLng> pts, {double maxZoom = 7.5}) {
    if (pts.isEmpty) return;
    if (pts.length == 1) {
      _animateCameraTo(pts.first, 5.5);
      return;
    }
    double minLat = 90, maxLat = -90, minLng = 180, maxLng = -180;
    for (final p in pts) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }
    final centerLat = (minLat + maxLat) / 2;
    final centerLng = (minLng + maxLng) / 2;
    final cosLat = math.max(0.25, math.cos(centerLat * math.pi / 180.0));

    // Comfortable framing margin around start, curved arc, and destination
    final spanLat = math.max(0.35, (maxLat - minLat) * 1.65);
    final spanLng = math.max(0.35, (maxLng - minLng) * 1.55 / cosLat);
    final effectiveSpan = math.max(spanLat, spanLng);

    final zoom = _zoomForSpan(effectiveSpan).clamp(1.65, maxZoom);
    _animateCameraTo(LatLng(centerLat, centerLng), zoom);
  }

  /// Smooth continuous Web Mercator zoom curve so short drives zoom tightly
  /// in (~8x), domestic flights frame cleanly (~4.5x), and global arcs pull wide (~2x).
  double _zoomForSpan(double degSpan) {
    final safeSpan = degSpan.clamp(0.25, 220.0);
    final continuous = math.log(360.0 / safeSpan) / math.ln2 - 0.15;
    return continuous.clamp(1.65, 9.2);
  }

  void _refreshRelevantStatesIfNeeded(Set<String> focusCountryIsos) {
    final sorted = focusCountryIsos.toList()..sort();
    final sig = sorted.join(',');
    if (sig == _cachedCountryIsoSig) return;
    _cachedCountryIsoSig = sig;

    if (focusCountryIsos.isEmpty) {
      // On initial landing screen before upload, render US states cleanly for the atlas backdrop
      _relevantStates = widget.geoIndex.states
          .where((s) => s.iso2.toUpperCase() == 'US')
          .toList(growable: false);
    } else {
      _relevantStates = widget.geoIndex.states
          .where((s) => focusCountryIsos.contains(s.iso2.toUpperCase()))
          .toList(growable: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    _syncCameraIfNeeded();

    final s = widget.state;
    final p = widget.palette;
    final bundle = s.activeBundle;
    final unlockedStates = s.unlockedStateIds;
    final unlockedCountries = s.unlockedCountryIds;

    // Determine which countries should render in warm cream + show state borders
    final focusCountryIsos = <String>{};
    if (bundle != null) {
      if (bundle.homeBase.countryIso2 != null &&
          bundle.homeBase.countryIso2!.isNotEmpty) {
        focusCountryIsos.add(bundle.homeBase.countryIso2!.toUpperCase());
      }
      for (final cid in bundle.allCountryIds) {
        if (s.excludedTerritoryIds.contains(cid)) continue;
        final cn = widget.geoIndex.countryById(cid);
        if (cn != null && cn.iso2.isNotEmpty) {
          focusCountryIsos.add(cn.iso2.toUpperCase());
        }
      }
    } else {
      focusCountryIsos.add('US');
    }

    _refreshRelevantStatesIfNeeded(focusCountryIsos);

    final countryPolygons = _buildCountryPolygons(
      p,
      focusCountryIsos,
      unlockedCountries,
    );
    final statePolygons = _buildStatePolygons(p, unlockedStates);
    final routePolylines = _buildPolylines(s, p);
    final markers = _buildMarkers(s, p, bundle);

    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: const LatLng(39.2, -96.5),
              initialZoom: 3.3,
              minZoom: 1.5,
              maxZoom: 12.0,
              backgroundColor: p.ocean,
              interactionOptions: const InteractionOptions(
                flags: InteractiveFlag.pinchZoom |
                    InteractiveFlag.drag |
                    InteractiveFlag.doubleTapZoom |
                    InteractiveFlag.scrollWheelZoom,
              ),
              onMapReady: () {
                _mapReady = true;
                _lastCameraKey = '';
                _syncCameraIfNeeded();
              },
            ),
            children: [
              // 1. World Countries base layer (muted sage / cream focus / golden unlocked)
              PolygonLayer(polygons: countryPolygons),

              // 2. States / Provinces layer (cream unvisited, warm golden conquered!)
              if (statePolygons.isNotEmpty)
                PolygonLayer(polygons: statePolygons),

              // 3. Travel paths (ghosted past trips + bold animated current trip)
              if (routePolylines.isNotEmpty)
                PolylineLayer(polylines: routePolylines),

              // 4. Home Base beacon, airport/city pills & animated vehicle head
              if (markers.isNotEmpty) MarkerLayer(markers: markers),
            ],
          ),

          // Top-center territory unlock celebration banner
          if (s.activeUnlockToast != null && s.status == TimelineLoadStatus.ready)
            Positioned(
              top: 12,
              left: 16,
              right: 16,
              child: Center(
                child: _UnlockBannerPill(
                  event: s.activeUnlockToast!,
                  palette: p,
                ),
              ),
            ),

          // Bottom-center tappable rolling Distance Odometer Pill (switches km <-> mi!)
          if (s.status == TimelineLoadStatus.ready && !s.isIntroPhase)
            Positioned(
              bottom: 14,
              left: 0,
              right: 0,
              child: Center(
                child: _DistanceOdometerPill(
                  distanceValue: s.convertDistance(s.liveDistanceKm),
                  unit: s.distanceUnit,
                  palette: p,
                  onTap: widget.onTapDistanceUnit,
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Polygon> _buildCountryPolygons(
    AtlasPalette p,
    Set<String> focusIsos,
    Set<String> unlockedCountryIds,
  ) {
    final out = <Polygon>[];
    final hasStateIsoSet = _relevantStates
        .map((s) => s.iso2.toUpperCase())
        .toSet();

    for (final country in widget.geoIndex.countries) {
      final iso = country.iso2.toUpperCase();
      final isFocus = focusIsos.contains(iso);
      final isUnlocked = unlockedCountryIds.contains(country.id);
      final renderedByStates = hasStateIsoSet.contains(iso);

      Color fill;
      if (isUnlocked && !renderedByStates) {
        fill = p.countryConquered;
      } else if (isFocus) {
        fill = p.landFocus;
      } else {
        fill = p.landMuted;
      }

      for (final ring in country.rings) {
        out.add(
          Polygon(
            points: ring,
            color: fill,
            borderColor: isFocus
                ? p.landBorder
                : p.ocean.withValues(alpha: 0.45),
            borderStrokeWidth: isFocus ? 0.9 : 0.6,
          ),
        );
      }
    }
    return out;
  }

  List<Polygon> _buildStatePolygons(
    AtlasPalette p,
    Set<String> unlockedStateIds,
  ) {
    final out = <Polygon>[];
    for (final st in _relevantStates) {
      final isUnlocked = unlockedStateIds.contains(st.id);
      for (final ring in st.rings) {
        out.add(
          Polygon(
            points: ring,
            color: isUnlocked ? p.stateConquered : p.landFocus,
            borderColor: isUnlocked ? p.stateConqueredBorder : p.landBorder,
            borderStrokeWidth: isUnlocked ? 1.15 : 0.75,
          ),
        );
      }
    }
    return out;
  }

  List<Polyline> _buildPolylines(TimelineState s, AtlasPalette p) {
    if (s.status != TimelineLoadStatus.ready ||
        s.isIntroPhase ||
        s.trips.isEmpty) {
      return const [];
    }

    final lines = <Polyline>[];

    // 1. Completed previous trips -> subtle ghost lines (just like screenshot!)
    final lastCompletedTrip = s.isFinished
        ? s.trips.length - 1
        : s.currentTripIndex - 1;
    for (int t = 0; t <= lastCompletedTrip && t < s.trips.length; t++) {
      for (final leg in s.trips[t].legs) {
        if (leg.renderPoints.length < 2) continue;
        final isFlight = leg.mode == TravelMode.flight;
        lines.add(
          Polyline(
            points: leg.renderPoints,
            strokeWidth: isFlight ? 1.6 : 2.0,
            color: isFlight
                ? p.flightGhost.withValues(alpha: 0.65)
                : p.groundRoute.withValues(alpha: 0.28),
            pattern: isFlight
                ? StrokePattern.dashed(segments: const [6, 6])
                : const StrokePattern.solid(),
          ),
        );
      }
    }

    if (s.isFinished) return lines;

    // 2. Active trip's completed legs + animated active leg
    final trip = s.activeTrip;
    if (trip == null) return lines;

    for (int l = 0; l <= s.currentLegIndex && l < trip.legs.length; l++) {
      final leg = trip.legs[l];
      if (leg.renderPoints.length < 2) continue;
      final isFlight = leg.mode == TravelMode.flight;
      final pts = (l == s.currentLegIndex)
          ? RouteGeometry.sampleAtProgress(
              leg.renderPoints,
              s.legProgress,
            ).visiblePoints
          : leg.renderPoints;
      if (pts.length < 2) continue;

      if (isFlight) {
        // White-cased dashed terracotta flight line (matches screenshot!)
        lines.add(
          Polyline(
            points: pts,
            strokeWidth: 3.4,
            color: p.flightRoute,
            borderStrokeWidth: 2.0,
            borderColor: Colors.white.withValues(alpha: 0.9),
            pattern: StrokePattern.dashed(segments: const [11, 7]),
          ),
        );
      } else {
        // Solid crisp road/rail route
        lines.add(
          Polyline(
            points: pts,
            strokeWidth: 3.2,
            color: p.groundRoute,
            borderStrokeWidth: 1.6,
            borderColor: Colors.white.withValues(alpha: 0.8),
          ),
        );
      }
    }

    return lines;
  }

  List<Marker> _buildMarkers(
    TimelineState s,
    AtlasPalette p,
    TimelineYearBundle? bundle,
  ) {
    if (bundle == null || s.status != TimelineLoadStatus.ready) {
      return const [];
    }

    final markers = <Marker>[];

    // 1. Home Base pulsing marker + crimson pill ("St. Cloud")
    markers.add(
      Marker(
        point: bundle.homeBase.location,
        width: 150,
        height: 62,
        alignment: Alignment.center,
        child: AnimatedBuilder(
          animation: _pulseAnim,
          builder: (context, _) {
            return _HomeBasePin(
              label: bundle.homeBase.cityName,
              pulse: _pulseAnim.value,
              palette: p,
            );
          },
        ),
      ),
    );

    if (s.isIntroPhase || s.isFinished) return markers;

    final leg = s.activeLeg;
    if (leg == null) return markers;

    // 2. Waypoint pill for flight airport origin (e.g., "MSP") if away from home
    if (leg.startAirportCode != null) {
      markers.add(
        Marker(
          point: leg.start,
          width: 96,
          height: 36,
          alignment: Alignment.centerLeft,
          child: _WaypointBadge(
            label: leg.startAirportCode!,
            palette: p,
          ),
        ),
      );
    }

    // 3. Destination pill once approaching arrival (>=0.72)
    if (s.legProgress >= 0.72) {
      markers.add(
        Marker(
          point: leg.end,
          width: 120,
          height: 36,
          alignment: Alignment.centerLeft,
          child: _WaypointBadge(
            label: leg.displayDestination,
            palette: p,
            highlighted: true,
          ),
        ),
      );
    }

    // 4. Moving Vehicle Head Icon (✈️ / 🚗 / 🏍️ / 🚆 / 🚌 / ⛴️)
    if (leg.renderPoints.length >= 2) {
      final sample = RouteGeometry.sampleAtProgress(
        leg.renderPoints,
        s.legProgress,
      );
      final isFlight = leg.mode == TravelMode.flight;
      markers.add(
        Marker(
          point: sample.headPosition,
          width: 40,
          height: 40,
          alignment: Alignment.center,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isFlight
                  ? Colors.white.withValues(alpha: 0.92)
                  : p.chromeBg.withValues(alpha: 0.92),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Center(
              child: Transform.rotate(
                angle: isFlight ? sample.headingRadians : 0.0,
                child: Icon(
                  leg.mode.icon,
                  size: isFlight ? 22 : 19,
                  color: isFlight ? p.coralFlight : leg.mode.colorFor(p),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return markers;
  }
}

class _HomeBasePin extends StatelessWidget {
  final String label;
  final double pulse;
  final AtlasPalette palette;

  const _HomeBasePin({
    required this.label,
    required this.pulse,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    final ringSize = 18.0 + pulse * 24.0;
    final ringOpacity = (1.0 - pulse).clamp(0.0, 1.0) * 0.45;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
          decoration: BoxDecoration(
            color: palette.homePinBg,
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.1,
            ),
          ),
        ),
        const SizedBox(height: 3),
        SizedBox(
          width: 30,
          height: 30,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: ringSize,
                height: ringSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: palette.homePinBg.withValues(alpha: ringOpacity),
                    width: 2,
                  ),
                ),
              ),
              Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: palette.homePinBg,
                  border: Border.all(color: Colors.white, width: 2.2),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _WaypointBadge extends StatelessWidget {
  final String label;
  final AtlasPalette palette;
  final bool highlighted;

  const _WaypointBadge({
    required this.label,
    required this.palette,
    this.highlighted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: highlighted ? palette.accentGold : palette.chromeBg,
            border: Border.all(color: Colors.white, width: 2),
          ),
        ),
        const SizedBox(width: 5),
        Flexible(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: highlighted
                  ? palette.chromeBg.withValues(alpha: 0.92)
                  : palette.waypointPillBg.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _DistanceOdometerPill extends StatelessWidget {
  final double distanceValue;
  final String unit;
  final AtlasPalette palette;
  final VoidCallback? onTap;

  const _DistanceOdometerPill({
    required this.distanceValue,
    required this.unit,
    required this.palette,
    this.onTap,
  });

  String _formatNumber(int value) {
    final str = value.toString();
    final buf = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) buf.write(',');
      buf.write(str[i]);
    }
    return buf.toString();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: palette.distancePillBg,
          borderRadius: BorderRadius.circular(24),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              _formatNumber(distanceValue.round()),
              style: TextStyle(
                color: palette.accentGold,
                fontSize: 20,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(width: 5),
            Text(
              unit,
              style: TextStyle(
                color: palette.chromeTextSecondary,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UnlockBannerPill extends StatelessWidget {
  final TerritoryUnlockEvent event;
  final AtlasPalette palette;

  const _UnlockBannerPill({
    required this.event,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      child: Container(
        key: ValueKey(event.territoryId),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: palette.chromeBg.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: palette.accentGold.withValues(alpha: 0.65),
            width: 1.2,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(event.flagEmoji, style: const TextStyle(fontSize: 15)),
            const SizedBox(width: 7),
            Text(
              '${event.name} unlocked!',
              style: TextStyle(
                color: palette.accentGold,
                fontSize: 13,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
