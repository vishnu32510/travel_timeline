import 'dart:math' as math;

import 'package:code_store_geo/code_store_geo.dart';

import '../../../core/config/app_constants.dart';
import '../models/geo_territory.dart';
import '../models/travel_mode.dart';
import '../models/travel_trip.dart';
import 'timeline_json_parser.dart';

/// Builds year-by-year + All-Time [TimelineDataset] with:
/// - Automatic Home Base detection
/// - Real highway/road breadcrumbs matched from `timelinePath`
/// - Curved flight arcs & IATA airport labels
/// - Chronological State & Country conquest unlock events
/// - Dynamic transport mode tallies
class TripBuilder {
  TripBuilder._();

  static TimelineDataset build({
    required ParsedTimelineRaw raw,
    required GeoTerritoryIndex geo,
    required String sourceName,
  }) {
    // Collect all years present in activities or visits.
    final yearSet = <int>{};
    for (final a in raw.activities) {
      yearSet.add(a.startTime.year);
    }
    for (final v in raw.visits) {
      yearSet.add(v.startTime.year);
    }
    final years = yearSet.toList()..sort((a, b) => b.compareTo(a)); // newest first

    final bundles = <int?, TimelineYearBundle>{};

    // Build individual year bundles (newest first) + All Time (null).
    for (final y in years) {
      final yVisits = raw.visits.where((v) => v.startTime.year == y).toList();
      final yActs = raw.activities.where((a) => a.startTime.year == y).toList();
      final yPaths = raw.pathPoints.where((p) => p.time.year == y).toList();

      final bundle = _buildBundle(
        year: y,
        visits: yVisits,
        activities: yActs,
        pathPoints: yPaths,
        geo: geo,
      );
      if (bundle != null) {
        bundles[y] = bundle;
      }
    }

    // Build All-Time bundle across entire timeline
    final allTime = _buildBundle(
      year: null,
      visits: raw.visits,
      activities: raw.activities,
      pathPoints: raw.pathPoints,
      geo: geo,
    );
    if (allTime != null) {
      bundles[null] = allTime;
    }

    final validYears = years.where((y) => bundles.containsKey(y)).toList();

    return TimelineDataset(
      sourceName: sourceName,
      detectedFormat: raw.detectedFormat,
      rawEntryCount: raw.rawEntryCount,
      availableYears: validYears,
      yearBundles: bundles,
    );
  }

  static TimelineYearBundle? _buildBundle({
    required int? year,
    required List<RawVisit> visits,
    required List<RawActivity> activities,
    required List<RawPathPoint> pathPoints,
    required GeoTerritoryIndex geo,
  }) {
    if (visits.isEmpty && activities.isEmpty) return null;

    final homeBase = _detectHomeBase(visits, activities, geo);

    // Filter to significant travel legs (skip tiny neighborhood errands)
    // and infer flights when an `unknown` leg spans >420 km quickly.
    final significantActs = <RawActivity>[];
    for (final act in activities) {
      final straightKm = GeoRouteGeometry.haversineKm(act.start, act.end);
      final effectiveKm = math.max(act.distanceKm, straightKm);

      var mode = act.mode;
      if (mode == TravelMode.other &&
          effectiveKm >= AppConstants.inferredFlightDistanceKm) {
        final hrs = math.max(
          0.25,
          act.endTime.difference(act.startTime).inSeconds / 3600.0,
        );
        if (effectiveKm / hrs > 220) {
          mode = TravelMode.flight;
        } else {
          mode = TravelMode.drive;
        }
      }

      // Keep flights unconditionally, inter-city legs >= minSignificantLegKm,
      // or legs that actually cross into a different state/country.
      final crossesState =
          straightKm >= 15.0 &&
          geo.lookupState(act.start)?.id != geo.lookupState(act.end)?.id;
      final keepByDist =
          mode == TravelMode.flight ||
          crossesState ||
          (effectiveKm >= AppConstants.minSignificantLegKm &&
              straightKm >= 18.0);
      if (!keepByDist) continue;

      // Filter out clearly impossible GPS glitches (>20,000 km single leg)
      if (straightKm > 20000) continue;

      significantActs.add(
        RawActivity(
          startTime: act.startTime,
          endTime: act.endTime,
          start: act.start,
          end: act.end,
          distanceKm: effectiveKm,
          mode: mode,
          waypoints: act.waypoints,
        ),
      );
    }

    // Also synthesize gap-bridges if user had visits far apart without a recorded flight
    final mergedActs = _synthesizeMissingFlightBridges(
      significantActs,
      visits,
      homeBase.location,
    );

    // Build chronological TravelLegs & attach timelinePath breadcrumbs
    final unlockedStates = <String>{};
    final unlockedCountries = <String>{};

    // Home state & country start unlocked at t=0
    if (homeBase.stateId != null) unlockedStates.add(homeBase.stateId!);
    if (homeBase.countryId != null) unlockedCountries.add(homeBase.countryId!);

    // Also record all visited states/countries from stationary visits so short stays aren't missed
    final allVisitedStates = <String>{...unlockedStates};
    final allVisitedCountries = <String>{...unlockedCountries};
    for (final v in visits) {
      final st = geo.lookupState(v.location);
      final cn = geo.lookupCountry(v.location);
      if (st != null) allVisitedStates.add(st.id);
      if (cn != null) allVisitedCountries.add(cn.id);
    }

    // Group significant legs into distinct away-from-home Trips
    final groupedRawTrips = _groupIntoTrips(mergedActs, homeBase.location);

    final trips = <TravelTrip>[];
    final totalModeCounts = <TravelMode, int>{};
    double totalDistanceKm = 0;

    // Binary-search index helper into sorted pathPoints
    int pathCursor = 0;

    for (int tIdx = 0; tIdx < groupedRawTrips.length; tIdx++) {
      final rawLegs = groupedRawTrips[tIdx];
      final builtLegs = <TravelLeg>[];
      final tripUnlocks = <TerritoryUnlockEvent>[];
      double tripDistKm = 0;

      // Find the farthest point from home in this trip to name the trip destination!
      LatLng farthestPoint = rawLegs.first.end;
      double farthestKm = -1;

      for (final act in rawLegs) {
        final dStart = GeoRouteGeometry.haversineKm(homeBase.location, act.start);
        final dEnd = GeoRouteGeometry.haversineKm(homeBase.location, act.end);
        if (dEnd > farthestKm) {
          farthestKm = dEnd;
          farthestPoint = act.end;
        }
        if (dStart > farthestKm) {
          farthestKm = dStart;
          farthestPoint = act.start;
        }

        // Gather render points
        List<LatLng> renderPts;
        if (act.mode == TravelMode.flight) {
          renderPts = GeoRouteGeometry.generateFlightArc(act.start, act.end);
        } else {
          final crumbs = <LatLng>[act.start];
          if (act.waypoints.isNotEmpty) {
            crumbs.addAll(act.waypoints);
          } else if (pathPoints.isNotEmpty) {
            // Advance cursor to act.startTime
            while (pathCursor < pathPoints.length &&
                pathPoints[pathCursor].time.isBefore(act.startTime)) {
              pathCursor++;
            }
            int scan = pathCursor;
            while (scan < pathPoints.length &&
                !pathPoints[scan].time.isAfter(act.endTime)) {
              crumbs.add(pathPoints[scan].point);
              scan++;
            }
          }
          crumbs.add(act.end);
          renderPts = GeoRouteGeometry.simplifyPath(crumbs, maxPoints: 36);
        }

        // Resolve start/end labels & IATA airport codes offline
        final startAirport = act.mode == TravelMode.flight
            ? geo.nearestAirport(act.start, maxKm: 45)
            : null;
        final endAirport = act.mode == TravelMode.flight
            ? geo.nearestAirport(act.end, maxKm: 45)
            : null;

        final startState = geo.lookupState(act.start);
        final startCountry = geo.lookupCountry(act.start);
        final endState = geo.lookupState(act.end);
        final endCountry = geo.lookupCountry(act.end);

        final startLabel = _resolveCityInState(
          geo,
          act.start,
          state: startState,
          country: startCountry,
        );
        final endLabel = _resolveCityInState(
          geo,
          act.end,
          state: endState,
          country: endCountry,
        );

        // Drop noisy same-city errands (e.g., "Charlotte -> Charlotte · 14 km")
        // unless it's a flight or a long scenic loop (>65 km) or crosses a border.
        final sameCity =
            startLabel.toLowerCase() == endLabel.toLowerCase() &&
            startState?.id == endState?.id;
        if (sameCity &&
            act.mode != TravelMode.flight &&
            act.distanceKm < AppConstants.minSameCityLegKm) {
          continue;
        }

        // Determine newly touched states & countries along this leg
        final touchedStates = <String>[];
        final touchedCountries = <String>[];

        void checkPoint(LatLng p, DateTime when) {
          final st = geo.lookupState(p);
          if (st != null) {
            allVisitedStates.add(st.id);
            if (!touchedStates.contains(st.id)) touchedStates.add(st.id);
            if (unlockedStates.add(st.id)) {
              tripUnlocks.add(
                TerritoryUnlockEvent(
                  territoryId: st.id,
                  name: st.name,
                  countryName: st.countryName,
                  iso2: st.iso2,
                  isCountry: false,
                  unlockedAt: when,
                  tripIndex: tIdx,
                ),
              );
            }
          }
          final cn = geo.lookupCountry(p);
          if (cn != null) {
            allVisitedCountries.add(cn.id);
            if (!touchedCountries.contains(cn.id)) touchedCountries.add(cn.id);
            if (unlockedCountries.add(cn.id)) {
              tripUnlocks.add(
                TerritoryUnlockEvent(
                  territoryId: cn.id,
                  name: cn.name,
                  countryName: cn.name,
                  iso2: cn.iso2,
                  isCountry: true,
                  unlockedAt: when,
                  tripIndex: tIdx,
                ),
              );
            }
          }
        }

        checkPoint(act.start, act.startTime);
        // For ground legs, also sample intermediate breadcrumbs so driven-through states unlock!
        if (act.mode != TravelMode.flight && renderPts.length > 2) {
          final stride = math.max(1, renderPts.length ~/ 6);
          for (int i = stride; i < renderPts.length - 1; i += stride) {
            checkPoint(renderPts[i], act.startTime);
          }
        }
        checkPoint(act.end, act.endTime);

        builtLegs.add(
          TravelLeg(
            startTime: act.startTime,
            endTime: act.endTime,
            start: act.start,
            end: act.end,
            mode: act.mode,
            distanceKm: act.distanceKm,
            renderPoints: renderPts,
            startLabel: startLabel,
            endLabel: endLabel,
            startAirportCode: startAirport?.iata,
            endAirportCode: endAirport?.iata,
            touchedStateIds: touchedStates,
            touchedCountryIds: touchedCountries,
          ),
        );

        tripDistKm += act.distanceKm;
        totalModeCounts[act.mode] = (totalModeCounts[act.mode] ?? 0) + 1;
      }

      if (builtLegs.isEmpty) continue;

      final destTitle = geo.resolvePlaceName(farthestPoint);
      final firstLeg = builtLegs.first;
      // Pick the primary flight/drive origin label (e.g., "MSP" if trip includes flight from MSP)
      final mainOutboundLeg = builtLegs.firstWhere(
        (l) => l.mode == TravelMode.flight,
        orElse: () => firstLeg,
      );
      final originLabel = mainOutboundLeg.displayOrigin;
      final destinationLabel = destTitle;

      trips.add(
        TravelTrip(
          index: trips.length,
          destinationTitle: destTitle,
          originLabel: originLabel,
          destinationLabel: destinationLabel,
          startTime: builtLegs.first.startTime,
          endTime: builtLegs.last.endTime,
          distanceKm: tripDistKm,
          legs: builtLegs,
          focusPoint: farthestPoint,
          newlyUnlocked: tripUnlocks,
        ),
      );
      totalDistanceKm += tripDistKm;
    }

    // Cap to a punchy max of ~45 trips for All-Time if someone has 12 years of daily commutes
    // while keeping all major long-distance trips.
    final curatedTrips = trips.length > 45
        ? _curateTopTrips(trips, maxTrips: 45)
        : trips;

    return TimelineYearBundle(
      year: year,
      homeBase: homeBase,
      trips: curatedTrips,
      allStateIds: allVisitedStates,
      allCountryIds: allVisitedCountries,
      totalModeCounts: totalModeCounts,
      totalDistanceKm: totalDistanceKm,
    );
  }

  /// Auto-detects the user's Home Base for the given time window.
  static HomeBaseInfo _detectHomeBase(
    List<RawVisit> visits,
    List<RawActivity> activities,
    GeoTerritoryIndex geo,
  ) {
    // Cluster points into 0.25° (~27 km) spatial bins, giving Home-tagged visits 5x weight.
    final binWeight = <String, double>{};
    final binLatSum = <String, double>{};
    final binLngSum = <String, double>{};
    final binCount = <String, int>{};

    void addVote(LatLng loc, double weight) {
      final bx = (loc.longitude * 4).round();
      final by = (loc.latitude * 4).round();
      final key = '$by:$bx';
      binWeight[key] = (binWeight[key] ?? 0) + weight;
      binLatSum[key] = (binLatSum[key] ?? 0) + loc.latitude;
      binLngSum[key] = (binLngSum[key] ?? 0) + loc.longitude;
      binCount[key] = (binCount[key] ?? 0) + 1;
    }

    for (final v in visits) {
      addVote(v.location, v.isHome ? 6.0 : 1.0);
    }
    if (binWeight.isEmpty) {
      for (final a in activities) {
        addVote(a.start, 1.0);
      }
    }

    LatLng bestLoc = const LatLng(39.5, -98.35);
    double bestWeight = -1;
    for (final entry in binWeight.entries) {
      if (entry.value > bestWeight) {
        bestWeight = entry.value;
        final c = binCount[entry.key]!;
        bestLoc = LatLng(
          binLatSum[entry.key]! / c,
          binLngSum[entry.key]! / c,
        );
      }
    }

    final state = geo.lookupState(bestLoc);
    final country = geo.lookupCountry(bestLoc);
    final cityName = _resolveCityInState(
      geo,
      bestLoc,
      state: state,
      country: country,
    );

    return HomeBaseInfo(
      location: bestLoc,
      cityName: cityName,
      stateName: state?.name ?? '',
      countryName: country?.name ?? state?.countryName ?? '',
      countryIso2: country?.iso2 ?? state?.iso2,
      stateId: state?.id,
      countryId: country?.id,
    );
  }

  /// Resolves a city name that stays consistent with the matched state polygon
  /// (avoids cross-river labels like "New York, New Jersey").
  static String _resolveCityInState(
    GeoTerritoryIndex geo,
    LatLng point, {
    GeoTerritory? state,
    GeoTerritory? country,
  }) {
    final st = state ?? geo.lookupState(point);
    final nearest = geo.nearestCity(point, maxKm: 90);
    if (nearest != null) {
      if (st == null ||
          nearest.stateName.isEmpty ||
          nearest.stateName.toLowerCase() == st.name.toLowerCase()) {
        return nearest.name;
      }
      // If nearest city is across a state border (e.g., Manhattan from NJ),
      // prefer a nearby city inside the same state within 45 km.
      OfflineCity? sameStateCity;
      double bestDist = 45.0;
      for (final c in geo.cities) {
        if (c.stateName.toLowerCase() != st.name.toLowerCase()) continue;
        final d = GeoRouteGeometry.haversineKm(point, LatLng(c.lat, c.lng));
        if (d < bestDist) {
          bestDist = d;
          sameStateCity = c;
        }
      }
      if (sameStateCity != null) return sameStateCity.name;
    }
    return geo.resolvePlaceName(point, state: st, country: country);
  }

  /// Inserts synthesized flight legs when consecutive visits jump >350 km with
  /// no recorded activity segment between them (very common when airplane mode is on).
  static List<RawActivity> _synthesizeMissingFlightBridges(
    List<RawActivity> activities,
    List<RawVisit> visits,
    LatLng home,
  ) {
    if (activities.isEmpty && visits.length >= 2) {
      final out = <RawActivity>[];
      for (int i = 0; i < visits.length - 1; i++) {
        final a = visits[i];
        final b = visits[i + 1];
        final d = GeoRouteGeometry.haversineKm(a.location, b.location);
        if (d < AppConstants.tripAwayThresholdKm) continue;
        out.add(
          RawActivity(
            startTime: a.endTime,
            endTime: b.startTime,
            start: a.location,
            end: b.location,
            distanceKm: d,
            mode: d > 350 ? TravelMode.flight : TravelMode.drive,
          ),
        );
      }
      return out;
    }

    final out = <RawActivity>[];
    for (int i = 0; i < activities.length; i++) {
      final cur = activities[i];
      if (out.isNotEmpty) {
        final prev = out.last;
        final gapKm = GeoRouteGeometry.haversineKm(prev.end, cur.start);
        // Only bridge large unrecorded jumps (>350 km) where airplane mode hid a flight
        if (gapKm >= 350 && gapKm <= 18000) {
          out.add(
            RawActivity(
              startTime: prev.endTime,
              endTime: cur.startTime,
              start: prev.end,
              end: cur.start,
              distanceKm: gapKm,
              mode: TravelMode.flight,
            ),
          );
        }
      }
      out.add(cur);
    }
    return out;
  }

  /// Groups chronological activity legs into distinct trips:
  /// A trip starts when moving away from Home Base (or >24h gap between away legs)
  /// and closes upon returning near Home Base.
  static List<List<RawActivity>> _groupIntoTrips(
    List<RawActivity> legs,
    LatLng home,
  ) {
    if (legs.isEmpty) return const [];

    final trips = <List<RawActivity>>[];
    var current = <RawActivity>[];

    bool isNearHome(LatLng p) =>
        GeoRouteGeometry.haversineKm(home, p) <= AppConstants.tripAwayThresholdKm;

    for (final leg in legs) {
      final startHome = isNearHome(leg.start);
      final endHome = isNearHome(leg.end);

      // Ignore purely local loops near home unless the leg itself is >50 km
      if (startHome && endHome && leg.distanceKm < 50) {
        continue;
      }

      if (current.isEmpty) {
        current.add(leg);
        if (endHome && !startHome) {
          trips.add(current);
          current = [];
        }
        continue;
      }

      final gapDays = leg.startTime.difference(current.last.endTime).inHours / 24.0;
      if (gapDays > 5.0 || (startHome && current.length >= 2)) {
        trips.add(current);
        current = [leg];
      } else {
        current.add(leg);
      }

      // Close trip once we arrive back at Home Base
      if (endHome && current.length >= 2) {
        trips.add(current);
        current = [];
      }
    }

    if (current.isNotEmpty) {
      trips.add(current);
    }

    // Fallback: if all movements were local/commutes, group into monthly/weekly chapters
    if (trips.isEmpty && legs.isNotEmpty) {
      final byMonth = <int, List<RawActivity>>{};
      for (final leg in legs) {
        (byMonth[leg.startTime.month] ??= []).add(leg);
      }
      final sortedMonths = byMonth.keys.toList()..sort();
      for (final m in sortedMonths) {
        trips.add(byMonth[m]!);
      }
    }

    return trips;
  }

  /// Keeps the most significant trips chronologically when a multi-year archive
  /// has hundreds of smaller trips.
  static List<TravelTrip> _curateTopTrips(
    List<TravelTrip> trips, {
    required int maxTrips,
  }) {
    // Score by unlock events + distance + flight count, then keep top N in chronological order
    final indexed = trips.asMap().entries.toList();
    indexed.sort((a, b) {
      final scoreA =
          a.value.newlyUnlocked.length * 5000 +
          a.value.distanceKm +
          a.value.legs.where((l) => l.mode == TravelMode.flight).length * 2000;
      final scoreB =
          b.value.newlyUnlocked.length * 5000 +
          b.value.distanceKm +
          b.value.legs.where((l) => l.mode == TravelMode.flight).length * 2000;
      return scoreB.compareTo(scoreA);
    });

    final selected = indexed.take(maxTrips).toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    return selected.asMap().entries.map((entry) {
      final t = entry.value.value;
      return TravelTrip(
        index: entry.key,
        destinationTitle: t.destinationTitle,
        originLabel: t.originLabel,
        destinationLabel: t.destinationLabel,
        startTime: t.startTime,
        endTime: t.endTime,
        distanceKm: t.distanceKm,
        legs: t.legs,
        focusPoint: t.focusPoint,
        newlyUnlocked: t.newlyUnlocked,
      );
    }).toList();
  }
}
