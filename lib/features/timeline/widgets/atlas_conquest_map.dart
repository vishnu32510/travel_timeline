import 'dart:math' as math;

import 'package:code_store_geo/code_store_geo.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../../../core/theme/app_theme.dart';
import '../cubit/timeline_state.dart';
import '../models/geo_territory.dart';
import '../models/travel_mode.dart';
import '../models/travel_trip.dart';

/// Editorial Atlas conquest map with a pro portrait-aware, exponentially damped
/// chase camera:
/// - Hard zoom ceiling at 5.4x so you ALWAYS see state borders, neighboring states,
///   and coastlines (never zooms into a blank yellow rectangle).
/// - Uses exact viewport width x height Mercator math so wide East-West flights
///   fit cleanly on narrow 9:16 portrait screens.
/// - Continuous exponential damping (never resets/stalls during rapid leg switches).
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
  /// Hard zoom limits tuned specifically for an Editorial Atlas (no street grid).
  static const double _minEditorialZoom = 1.75;
  static const double _maxEditorialZoom = 5.4;

  final MapController _mapController = MapController();
  late final AnimationController _pulseAnim;
  late final Ticker _cameraTicker;
  Duration _lastCamTick = Duration.zero;

  LatLng _currentCenter = const LatLng(39.2, -96.5);
  double _currentZoom = 3.1;
  LatLng _targetCenter = const LatLng(39.2, -96.5);
  double _targetZoom = 3.1;

  Size _viewportSize = const Size(390, 520);
  bool _mapReady = false;
  bool _hasSnappedInitial = false;

  String _cachedCountryIsoSig = '';
  List<GeoTerritory> _relevantStates = const [];

  @override
  void initState() {
    super.initState();
    _pulseAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..repeat();

    _cameraTicker = createTicker(_onCameraTick)..start();
  }

  @override
  void dispose() {
    _cameraTicker.dispose();
    _pulseAnim.dispose();
    super.dispose();
  }

  void _onCameraTick(Duration elapsed) {
    if (_lastCamTick == Duration.zero) {
      _lastCamTick = elapsed;
      return;
    }
    final dt = (elapsed - _lastCamTick).inMicroseconds / 1000000.0;
    _lastCamTick = elapsed;
    if (!_mapReady || dt <= 0 || dt > 0.25) return;

    final s = widget.state;
    if (!s.followCamera || s.status != TimelineLoadStatus.ready) return;

    _computeIdealCameraTarget(s);

    // Frame-rate-independent exponential chase damping — adapts smoothly to 1x/2x/4x
    // without ever resetting or stalling between rapid leg transitions!
    final responsiveness = s.isExporting
        ? 10.5
        : (4.2 + (s.speedMultiplier - 1.0) * 1.9);
    final alpha = _hasSnappedInitial
        ? (1.0 - math.exp(-dt * responsiveness)).clamp(0.0, 1.0)
        : 1.0;
    _hasSnappedInitial = true;

    final dLat = _targetCenter.latitude - _currentCenter.latitude;
    final dLng = _targetCenter.longitude - _currentCenter.longitude;
    final dZoom = _targetZoom - _currentZoom;

    if (dLat.abs() < 1e-4 && dLng.abs() < 1e-4 && dZoom.abs() < 1e-3) {
      return;
    }

    _currentCenter = LatLng(
      (_currentCenter.latitude + dLat * alpha).clamp(-75.0, 75.0),
      (_currentCenter.longitude + dLng * alpha).clamp(-179.5, 179.5),
    );
    _currentZoom = (_currentZoom + dZoom * alpha).clamp(
      _minEditorialZoom,
      _maxEditorialZoom,
    );

    try {
      _mapController.move(_currentCenter, _currentZoom);
    } catch (_) {}
  }

  void _computeIdealCameraTarget(TimelineState s) {
    final bundle = s.activeBundle;
    if (bundle == null) return;

    // 1. Intro phase: frame home country cleanly (e.g., continental US at ~3.0x)
    if (s.isIntroPhase) {
      final homeCountry = bundle.homeBase.countryId != null
          ? widget.geoIndex.countryById(bundle.homeBase.countryId!)
          : null;
      if (homeCountry != null && homeCountry.iso2.toUpperCase() == 'US') {
        final fit = _fitBoundsForViewport(
          minLat: 24.5,
          maxLat: 49.5,
          minLng: -125.0,
          maxLng: -66.5,
          maxZoom: 3.6,
        );
        _targetCenter = fit.$1;
        _targetZoom = fit.$2;
        return;
      }
      if (homeCountry != null) {
        final fit = _fitBoundsForViewport(
          minLat: homeCountry.bbox.minLat,
          maxLat: homeCountry.bbox.maxLat,
          minLng: homeCountry.bbox.minLng,
          maxLng: homeCountry.bbox.maxLng,
          maxZoom: 5.0,
        );
        _targetCenter = fit.$1;
        _targetZoom = fit.$2;
        return;
      }
      _targetCenter = bundle.homeBase.location;
      _targetZoom = 4.2;
      return;
    }

    // 2. Finished: pull back smoothly to frame ALL trips conquered in this window
    if (s.isFinished) {
      final pts = <LatLng>[bundle.homeBase.location];
      for (final trip in s.trips) {
        for (final leg in trip.legs) {
          pts.add(leg.start);
          pts.add(leg.end);
        }
      }
      final fit = _fitPointsForViewport(pts, maxZoom: 4.8);
      _targetCenter = fit.$1;
      _targetZoom = fit.$2;
      return;
    }

    // 3. Active leg: fit the leg's corridor (start + curved arc + destination)
    // using real portrait viewport math, gently biased toward the live moving head!
    final leg = s.activeLeg;
    if (leg != null) {
      final pts = <LatLng>[leg.start, leg.end, ...leg.renderPoints];
      final maxZoom = leg.mode == TravelMode.flight ? 4.8 : _maxEditorialZoom;
      final fit = _fitPointsForViewport(pts, maxZoom: maxZoom);

      if (leg.renderPoints.length >= 2) {
        final head = GeoRouteGeometry.sampleAtProgress(
          leg.renderPoints,
          s.legProgress,
        ).headPosition;
        // Subtle 28% chase blend toward moving vehicle head keeps the plane/car
        // centered without letting endpoints drift offscreen!
        _targetCenter = LatLng(
          fit.$1.latitude * 0.72 + head.latitude * 0.28,
          fit.$1.longitude * 0.72 + head.longitude * 0.28,
        );
      } else {
        _targetCenter = fit.$1;
      }
      _targetZoom = fit.$2;
      return;
    }

    _targetCenter = bundle.homeBase.location;
    _targetZoom = 4.2;
  }

  (LatLng, double) _fitPointsForViewport(
    List<LatLng> pts, {
    double maxZoom = _maxEditorialZoom,
  }) {
    if (pts.isEmpty) return (const LatLng(39.2, -96.5), 3.1);
    if (pts.length == 1) return (pts.first, math.min(4.8, maxZoom));
    double minLat = 90, maxLat = -90, minLng = 180, maxLng = -180;
    for (final p in pts) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }
    return _fitBoundsForViewport(
      minLat: minLat,
      maxLat: maxLat,
      minLng: minLng,
      maxLng: maxLng,
      maxZoom: maxZoom,
    );
  }

  /// Exact Web Mercator viewport fit accounting for portrait screen width x height
  /// and safe top/bottom padding for the unlock pill & distance odometer.
  (LatLng, double) _fitBoundsForViewport({
    required double minLat,
    required double maxLat,
    required double minLng,
    required double maxLng,
    required double maxZoom,
  }) {
    final w = math.max(240.0, _viewportSize.width) * 0.74;
    final h = math.max(240.0, _viewportSize.height) * 0.68;

    final centerLat = ((minLat + maxLat) / 2).clamp(-75.0, 75.0);
    final centerLng = ((minLng + maxLng) / 2).clamp(-179.0, 179.0);

    // Minimum ~4.5° span so short drives still show state borders & context!
    final spanLng = math.max(4.5, (maxLng - minLng).abs());
    final zLng = math.log((w * 360.0) / (256.0 * spanLng)) / math.ln2;

    final mercMin = _mercatorY(minLat.clamp(-80.0, 80.0));
    final mercMax = _mercatorY(maxLat.clamp(-80.0, 80.0));
    final spanMercY = math.max(0.08, (mercMax - mercMin).abs());
    final zLat =
        math.log((h * 2.0 * math.pi) / (256.0 * spanMercY)) / math.ln2;

    final zoom = math.min(zLng, zLat).clamp(_minEditorialZoom, maxZoom);
    return (LatLng(centerLat, centerLng), zoom);
  }

  static double _mercatorY(double latDeg) {
    final rad = latDeg * math.pi / 180.0;
    return math.log(math.tan(math.pi / 4.0 + rad / 2.0));
  }

  void _refreshRelevantStatesIfNeeded(Set<String> focusCountryIsos) {
    final sorted = focusCountryIsos.toList()..sort();
    final sig = sorted.join(',');
    if (sig == _cachedCountryIsoSig) return;
    _cachedCountryIsoSig = sig;

    if (focusCountryIsos.isEmpty) {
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
    final s = widget.state;
    final p = widget.palette;
    final bundle = s.activeBundle;
    final unlockedStates = s.unlockedStateIds;
    final unlockedCountries = s.unlockedCountryIds;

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

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth.isFinite && constraints.maxHeight.isFinite) {
          _viewportSize = Size(constraints.maxWidth, constraints.maxHeight);
        }

        return ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: _currentCenter,
                  initialZoom: _currentZoom,
                  minZoom: 1.5,
                  maxZoom: 10.0,
                  backgroundColor: p.ocean,
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.pinchZoom |
                        InteractiveFlag.drag |
                        InteractiveFlag.doubleTapZoom |
                        InteractiveFlag.scrollWheelZoom,
                  ),
                  onMapReady: () {
                    _mapReady = true;
                    _hasSnappedInitial = false;
                  },
                ),
                children: [
                  PolygonLayer(polygons: countryPolygons),
                  if (statePolygons.isNotEmpty)
                    PolygonLayer(polygons: statePolygons),
                  if (routePolylines.isNotEmpty)
                    PolylineLayer(polylines: routePolylines),
                  if (markers.isNotEmpty) MarkerLayer(markers: markers),
                ],
              ),

              // Top-center territory unlock celebration banner (auto-dismisses after 2.2s)
              Positioned(
                top: 12,
                left: 16,
                right: 16,
                child: Center(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 260),
                    child:
                        (s.activeUnlockToast != null &&
                            s.status == TimelineLoadStatus.ready)
                        ? _UnlockBannerPill(
                            key: ValueKey(s.activeUnlockToast!.territoryId),
                            event: s.activeUnlockToast!,
                            palette: p,
                          )
                        : const SizedBox.shrink(key: ValueKey('empty_toast')),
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
      },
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

    final trip = s.activeTrip;
    if (trip == null) return lines;

    for (int l = 0; l <= s.currentLegIndex && l < trip.legs.length; l++) {
      final leg = trip.legs[l];
      if (leg.renderPoints.length < 2) continue;
      final isFlight = leg.mode == TravelMode.flight;
      final pts = (l == s.currentLegIndex)
          ? GeoRouteGeometry.sampleAtProgress(
              leg.renderPoints,
              s.legProgress,
            ).visiblePoints
          : leg.renderPoints;
      if (pts.length < 2) continue;

      if (isFlight) {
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

    markers.add(
      Marker(
        point: bundle.homeBase.location,
        width: 150,
        height: 62,
        alignment: Alignment.center,
        child: AnimatedBuilder(
          animation: _pulseAnim,
          builder: (context, _) {
            return PulsingMapPin(
              label: bundle.homeBase.cityName,
              pulse: _pulseAnim.value,
              color: p.homePinBg,
            );
          },
        ),
      ),
    );

    if (s.isIntroPhase || s.isFinished) return markers;

    final leg = s.activeLeg;
    if (leg == null) return markers;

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

    if (s.legProgress >= 0.65) {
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

    if (leg.renderPoints.length >= 2) {
      final sample = GeoRouteGeometry.sampleAtProgress(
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
    super.key,
    required this.event,
    required this.palette,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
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
    );
  }
}
