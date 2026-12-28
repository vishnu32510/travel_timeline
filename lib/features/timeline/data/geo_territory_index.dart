import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;
import 'package:latlong2/latlong.dart';

import '../../../core/config/app_constants.dart';
import '../models/geo_territory.dart';
import 'route_geometry.dart';

/// Offline geographic index for countries, states/provinces, cities, and airports.
///
/// Uses bounding-box pre-filtering + Ray-Casting point-in-polygon so thousands
/// of coordinates resolve to exact territories in milliseconds with zero APIs.
class GeoTerritoryIndex {
  List<GeoTerritory> _countries = const [];
  List<GeoTerritory> _states = const [];
  List<OfflineCity> _cities = const [];
  List<OfflineAirport> _airports = const [];

  Map<String, GeoTerritory> _countryById = const {};
  Map<String, GeoTerritory> _countryByIso2 = const {};
  Map<String, GeoTerritory> _stateById = const {};

  // Coarse 5°x5° spatial grid bucket for ultra-fast state lookup across 4,381 admin-1 shapes.
  final Map<int, List<GeoTerritory>> _stateGrid = {};
  final Map<int, List<GeoTerritory>> _countryGrid = {};

  bool _isLoaded = false;
  bool get isLoaded => _isLoaded;

  List<GeoTerritory> get countries => _countries;
  List<GeoTerritory> get states => _states;

  GeoTerritory? countryById(String id) => _countryById[id];
  GeoTerritory? countryByIso2(String iso2) =>
      _countryByIso2[iso2.toUpperCase()];
  GeoTerritory? stateById(String id) => _stateById[id];

  /// Total states/provinces in our atlas for a given country ISO2 (e.g., US = 50/51).
  int totalStatesForCountry(String iso2) {
    final code = iso2.toUpperCase();
    if (code == 'US') return 50;
    return _states.where((s) => s.iso2.toUpperCase() == code).length;
  }

  /// Offline search across our bundled 5,500 world cities for Home Base override.
  List<OfflineCity> searchCities(String query, {int limit = 25}) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return _cities.take(limit).toList(growable: false);
    final startsWith = <OfflineCity>[];
    final contains = <OfflineCity>[];
    for (final c in _cities) {
      final nameL = c.name.toLowerCase();
      final stateL = c.stateName.toLowerCase();
      if (nameL.startsWith(q)) {
        startsWith.add(c);
      } else if (nameL.contains(q) || stateL.contains(q)) {
        contains.add(c);
      }
      if (startsWith.length >= limit) break;
    }
    return [...startsWith, ...contains].take(limit).toList(growable: false);
  }

  /// Loads bundled GeoJSON assets from Flutter's [rootBundle].
  Future<void> ensureLoaded() async {
    if (_isLoaded) return;
    final results = await Future.wait([
      rootBundle.loadString(AppConstants.countriesAsset),
      rootBundle.loadString(AppConstants.statesAsset),
      rootBundle.loadString(AppConstants.placesAsset),
    ]);
    loadFromJsonStrings(
      countriesJson: results[0],
      statesJson: results[1],
      placesJson: results[2],
    );
  }

  /// Pure-Dart loader used both in isolates and unit tests.
  void loadFromJsonStrings({
    required String countriesJson,
    required String statesJson,
    required String placesJson,
  }) {
    if (_isLoaded) return;

    _countries = _parseTerritories(
      jsonDecode(countriesJson) as List<dynamic>,
      isCountry: true,
    );
    _states = _parseTerritories(
      jsonDecode(statesJson) as List<dynamic>,
      isCountry: false,
    );

    _countryById = {for (final c in _countries) c.id: c};
    _countryByIso2 = {
      for (final c in _countries)
        if (c.iso2.isNotEmpty) c.iso2.toUpperCase(): c,
    };
    _stateById = {for (final s in _states) s.id: s};

    _buildSpatialGrid(_countries, _countryGrid);
    _buildSpatialGrid(_states, _stateGrid);

    final placesMap = jsonDecode(placesJson) as Map<String, dynamic>;
    final rawCities = (placesMap['cities'] as List<dynamic>?) ?? const [];
    _cities = rawCities.map((row) {
      final r = row as List<dynamic>;
      return OfflineCity(
        name: r[0] as String,
        stateName: (r[1] as String?) ?? '',
        iso2: (r[2] as String?) ?? '',
        lat: (r[3] as num).toDouble(),
        lng: (r[4] as num).toDouble(),
      );
    }).toList(growable: false);

    final rawAirports = (placesMap['airports'] as List<dynamic>?) ?? const [];
    _airports = rawAirports.map((row) {
      final r = row as List<dynamic>;
      return OfflineAirport(
        iata: r[0] as String,
        city: (r[1] as String?) ?? '',
        iso2: (r[2] as String?) ?? '',
        lat: (r[3] as num).toDouble(),
        lng: (r[4] as num).toDouble(),
      );
    }).toList(growable: false);

    _isLoaded = true;
  }

  /// Returns the country containing [point], using the high-res state match
  /// first plus a border-edge disambiguation check to avoid false positives
  /// right along international borders (e.g., Niagara Falls NY vs Ontario).
  GeoTerritory? lookupCountry(LatLng point) {
    final st = lookupState(point);
    if (st != null && st.iso2.isNotEmpty) {
      final byIso = _countryByIso2[st.iso2.toUpperCase()];
      if (byIso != null) return byIso;
    }

    final rawCountry = _rawLookupCountry(point);
    if (rawCountry == null) return null;

    // Border-edge guard: if point sits within 6 km of the polygon border and
    // a known city < 8 km away belongs to another country, prefer that country.
    if (_minDistanceToRingsKm(point, rawCountry.rings) <= 6.0) {
      final city = nearestCity(point, maxKm: 8.0);
      if (city != null &&
          city.iso2.isNotEmpty &&
          city.iso2.toUpperCase() != rawCountry.iso2.toUpperCase()) {
        final alt = _countryByIso2[city.iso2.toUpperCase()];
        if (alt != null) return alt;
      }
    }
    return rawCountry;
  }

  GeoTerritory? _rawLookupCountry(LatLng point) {
    final candidates = _countryGrid[_gridKey(point.latitude, point.longitude)];
    if (candidates == null) return null;
    for (final territory in candidates) {
      if (!territory.bbox.contains(point.latitude, point.longitude)) continue;
      if (_containsPoint(territory.rings, point.latitude, point.longitude)) {
        return territory;
      }
    }
    return null;
  }

  /// Returns the state/province containing [point], with border-edge
  /// disambiguation when a generalized border cuts across a border city.
  GeoTerritory? lookupState(LatLng point) {
    final candidates = _stateGrid[_gridKey(point.latitude, point.longitude)];
    if (candidates == null) return null;
    GeoTerritory? matched;
    for (final territory in candidates) {
      if (!territory.bbox.contains(point.latitude, point.longitude)) continue;
      if (_containsPoint(territory.rings, point.latitude, point.longitude)) {
        matched = territory;
        break;
      }
    }
    if (matched == null) return null;

    // Border-edge disambiguation (e.g., Niagara Falls NY 500m from Ontario border)
    if (_minDistanceToRingsKm(point, matched.rings) <= 6.0) {
      final city = nearestCity(point, maxKm: 8.0);
      if (city != null &&
          city.iso2.isNotEmpty &&
          city.iso2.toUpperCase() != matched.iso2.toUpperCase()) {
        final targetIso = city.iso2.toUpperCase();
        final targetStateName = city.stateName.toLowerCase();
        for (final cand in candidates) {
          if (cand.iso2.toUpperCase() != targetIso) continue;
          if (targetStateName.isNotEmpty &&
              cand.name.toLowerCase() == targetStateName) {
            return cand;
          }
        }
        // Fallback: closest state polygon in the city's country
        GeoTerritory? closestAlt;
        double bestDist = 12.0;
        for (final cand in candidates) {
          if (cand.iso2.toUpperCase() != targetIso) continue;
          final d = _minDistanceToRingsKm(point, cand.rings);
          if (d < bestDist) {
            bestDist = d;
            closestAlt = cand;
          }
        }
        if (closestAlt != null) return closestAlt;
      }
    }
    return matched;
  }

  /// Approximate minimum distance (km) from [point] to any segment of [rings].
  static double _minDistanceToRingsKm(
    LatLng point,
    List<List<LatLng>> rings,
  ) {
    final cosLat = math.max(0.2, math.cos(point.latitude * math.pi / 180.0));
    const kmPerDeg = 111.32;
    double bestSq = double.infinity;

    for (final ring in rings) {
      for (int i = 0; i < ring.length - 1; i++) {
        final a = ring[i];
        final b = ring[i + 1];
        final ax = (a.longitude - point.longitude) * cosLat;
        final ay = a.latitude - point.latitude;
        final bx = (b.longitude - point.longitude) * cosLat;
        final by = b.latitude - point.latitude;
        final dx = bx - ax;
        final dy = by - ay;
        final lenSq = dx * dx + dy * dy;
        double distSq;
        if (lenSq < 1e-12) {
          distSq = ax * ax + ay * ay;
        } else {
          final t = ((-ax * dx - ay * dy) / lenSq).clamp(0.0, 1.0);
          final px = ax + t * dx;
          final py = ay + t * dy;
          distSq = px * px + py * py;
        }
        if (distSq < bestSq) bestSq = distSq;
      }
    }
    return bestSq.isFinite ? math.sqrt(bestSq) * kmPerDeg : double.infinity;
  }

  /// Finds the closest major city within [maxKm] (defaults to 150 km).
  OfflineCity? nearestCity(LatLng point, {double maxKm = 150.0}) {
    OfflineCity? best;
    double bestDist = maxKm;
    // Fast degree pre-filter (~1.6 deg ≈ 175 km)
    final degTol = (maxKm / 111.0) * 1.4 + 0.5;
    for (final city in _cities) {
      if ((city.lat - point.latitude).abs() > degTol) continue;
      final lngDiff = (city.lng - point.longitude).abs();
      if (lngDiff > degTol * 2.2 && lngDiff < 350) continue;
      final d = RouteGeometry.haversineKm(point, LatLng(city.lat, city.lng));
      if (d < bestDist) {
        bestDist = d;
        best = city;
      }
    }
    return best;
  }

  /// Finds the closest commercial airport with a 3-letter IATA code within [maxKm].
  OfflineAirport? nearestAirport(LatLng point, {double maxKm = 45.0}) {
    OfflineAirport? best;
    double bestDist = maxKm;
    final degTol = (maxKm / 111.0) * 1.5 + 0.25;
    for (final airport in _airports) {
      if ((airport.lat - point.latitude).abs() > degTol) continue;
      final lngDiff = (airport.lng - point.longitude).abs();
      if (lngDiff > degTol * 2.2 && lngDiff < 350) continue;
      final d = RouteGeometry.haversineKm(
        point,
        LatLng(airport.lat, airport.lng),
      );
      if (d < bestDist) {
        bestDist = d;
        best = airport;
      }
    }
    return best;
  }

  /// Produces a friendly human label (e.g., "Tucson", "Bengaluru", "California")
  /// completely offline.
  String resolvePlaceName(LatLng point, {GeoTerritory? state, GeoTerritory? country}) {
    final city = nearestCity(point, maxKm: 110);
    if (city != null) return city.name;
    final st = state ?? lookupState(point);
    if (st != null && st.name.isNotEmpty) return st.name;
    final cn = country ?? lookupCountry(point);
    if (cn != null && cn.name.isNotEmpty) return cn.name;
    return '${point.latitude.toStringAsFixed(1)}°, ${point.longitude.toStringAsFixed(1)}°';
  }

  List<GeoTerritory> _parseTerritories(
    List<dynamic> list, {
    required bool isCountry,
  }) {
    final result = <GeoTerritory>[];
    for (int i = 0; i < list.length; i++) {
      final item = list[i] as Map<String, dynamic>;
      final name = (item['n'] as String?) ?? '';
      final iso2 = (item['c'] as String?) ?? '';
      final countryName = isCountry ? name : ((item['cn'] as String?) ?? '');
      final postal = (item['p'] as String?) ?? (item['a3'] as String?) ?? '';
      final geom = item['g'] as Map<String, dynamic>?;
      if (geom == null || name.isEmpty) continue;

      final rings = _extractRings(geom);
      if (rings.isEmpty) continue;

      double minLat = 90, maxLat = -90, minLng = 180, maxLng = -180;
      for (final ring in rings) {
        for (final pt in ring) {
          if (pt.latitude < minLat) minLat = pt.latitude;
          if (pt.latitude > maxLat) maxLat = pt.latitude;
          if (pt.longitude < minLng) minLng = pt.longitude;
          if (pt.longitude > maxLng) maxLng = pt.longitude;
        }
      }

      final id = isCountry
          ? 'C_${iso2.isNotEmpty ? iso2 : i}_$name'
          : 'S_${iso2}_${name}_$i';

      result.add(
        GeoTerritory(
          id: id,
          name: name,
          countryName: countryName,
          iso2: iso2,
          postal: postal,
          isCountry: isCountry,
          rings: rings,
          bbox: GeoBBox(
            minLat: minLat,
            maxLat: maxLat,
            minLng: minLng,
            maxLng: maxLng,
          ),
        ),
      );
    }
    return result;
  }

  List<List<LatLng>> _extractRings(Map<String, dynamic> geom) {
    final type = geom['type'] as String?;
    final coords = geom['coordinates'] as List<dynamic>?;
    if (coords == null) return const [];

    final rings = <List<LatLng>>[];
    if (type == 'Polygon') {
      if (coords.isNotEmpty) {
        final outer = _toLatLngList(coords.first as List<dynamic>);
        if (outer.length >= 3) rings.add(outer);
      }
    } else if (type == 'MultiPolygon') {
      for (final poly in coords) {
        final polyList = poly as List<dynamic>;
        if (polyList.isNotEmpty) {
          final outer = _toLatLngList(polyList.first as List<dynamic>);
          if (outer.length >= 3) rings.add(outer);
        }
      }
    }
    return rings;
  }

  List<LatLng> _toLatLngList(List<dynamic> rawRing) {
    final pts = <LatLng>[];
    for (final c in rawRing) {
      final pair = c as List<dynamic>;
      final lng = (pair[0] as num).toDouble().clamp(-180.0, 180.0);
      final lat = (pair[1] as num).toDouble().clamp(-85.0, 85.0);
      pts.add(LatLng(lat, lng));
    }
    return pts;
  }

  void _buildSpatialGrid(
    List<GeoTerritory> territories,
    Map<int, List<GeoTerritory>> grid,
  ) {
    grid.clear();
    for (final t in territories) {
      final minY = _cellCoord(t.bbox.minLat);
      final maxY = _cellCoord(t.bbox.maxLat);
      final minX = _cellCoord(t.bbox.minLng);
      final maxX = _cellCoord(t.bbox.maxLng);
      for (int y = minY; y <= maxY; y++) {
        for (int x = minX; x <= maxX; x++) {
          final key = (y + 100) * 1000 + (x + 100);
          (grid[key] ??= []).add(t);
        }
      }
    }
  }

  static int _cellCoord(double deg) => (deg / 5.0).floor();

  static int _gridKey(double lat, double lng) {
    final y = _cellCoord(lat);
    final x = _cellCoord(lng);
    return (y + 100) * 1000 + (x + 100);
  }

  /// Standard Ray-Casting point-in-polygon across outer rings.
  static bool _containsPoint(List<List<LatLng>> rings, double lat, double lng) {
    for (final ring in rings) {
      if (_ringContains(ring, lat, lng)) return true;
    }
    return false;
  }

  static bool _ringContains(List<LatLng> ring, double lat, double lng) {
    bool inside = false;
    final n = ring.length;
    for (int i = 0, j = n - 1; i < n; j = i++) {
      final yi = ring[i].latitude;
      final xi = ring[i].longitude;
      final yj = ring[j].latitude;
      final xj = ring[j].longitude;

      final intersects =
          ((yi > lat) != (yj > lat)) &&
          (lng <
              (xj - xi) * (lat - yi) / ((yj - yi).abs() < 1e-12 ? 1e-12 : (yj - yi)) +
                  xi);
      if (intersects) inside = !inside;
    }
    return inside;
  }

  /// Helper to check if a bounding box is wide enough for country-level zoom.
  static double spanDegrees(GeoBBox bbox) {
    return math.max(bbox.maxLat - bbox.minLat, bbox.maxLng - bbox.minLng);
  }
}
