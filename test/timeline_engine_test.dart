import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:travel_timeline/features/timeline/cubit/timeline_state.dart';
import 'package:travel_timeline/features/timeline/data/geo_territory_index.dart';
import 'package:travel_timeline/features/timeline/data/route_geometry.dart';
import 'package:travel_timeline/features/timeline/data/timeline_json_parser.dart';
import 'package:travel_timeline/features/timeline/data/trip_builder.dart';
import 'package:travel_timeline/features/timeline/models/travel_mode.dart';
import 'package:travel_timeline/features/timeline/models/travel_trip.dart';

void main() {
  late GeoTerritoryIndex geo;

  setUpAll(() {
    geo = GeoTerritoryIndex()
      ..loadFromJsonStrings(
        countriesJson: File('assets/geo/countries.json').readAsStringSync(),
        statesJson: File('assets/geo/states.json').readAsStringSync(),
        placesJson: File('assets/geo/places_airports.json').readAsStringSync(),
      );
  });

  group('GeoTerritoryIndex (Offline PIP + Cities + Airports)', () {
    test('loads countries, states, cities, and airports cleanly', () {
      expect(geo.countries.length, greaterThan(150));
      expect(geo.states.length, greaterThan(3000));
    });

    test('matches known US, India, and Japan coordinates offline', () {
      // St. Cloud, Minnesota
      final mn = geo.lookupState(const LatLng(45.5579, -94.1632));
      final us = geo.lookupCountry(const LatLng(45.5579, -94.1632));
      expect(mn?.name, 'Minnesota');
      expect(us?.iso2, 'US');

      // Tucson, Arizona
      final az = geo.lookupState(const LatLng(32.2226, -110.9747));
      expect(az?.name, 'Arizona');

      // Bengaluru, Karnataka, India
      final ka = geo.lookupState(const LatLng(12.9716, 77.5946));
      final india = geo.lookupCountry(const LatLng(12.9716, 77.5946));
      expect(ka?.name, 'Karnataka');
      expect(india?.iso2, 'IN');

      // Tokyo, Japan
      final jp = geo.lookupCountry(const LatLng(35.6762, 139.6503));
      expect(jp?.iso2, 'JP');

      // MSP airport lookup
      final msp = geo.nearestAirport(const LatLng(44.8848, -93.2223));
      expect(msp?.iata, 'MSP');

      // BLR airport lookup
      final blr = geo.nearestAirport(const LatLng(13.1986, 77.7066));
      expect(blr?.iata, 'BLR');

      // Border-edge disambiguation: Niagara Falls, NY (~500m from Ontario border)
      // MUST resolve to New York / United States, NOT Ontario / Canada!
      final nfState = geo.lookupState(const LatLng(43.085476, -79.06443));
      final nfCountry = geo.lookupCountry(const LatLng(43.085476, -79.06443));
      expect(nfState?.name, 'New York');
      expect(nfCountry?.iso2, 'US');
    });
  });

  group('TimelineJsonParser (All 4 Google Formats)', () {
    test('parses iOS on-device root-array JSON', () {
      const sample = '''
      [
        {
          "startTime": "2026-01-12T07:00:00.000-06:00",
          "endTime": "2026-01-12T08:00:00.000-06:00",
          "visit": {
            "topCandidate": {
              "semanticType": "Home",
              "placeLocation": "geo:45.5579,-94.1632"
            }
          }
        },
        {
          "startTime": "2026-01-12T10:00:00.000-06:00",
          "endTime": "2026-01-12T13:30:00.000-07:00",
          "activity": {
            "start": "geo:44.8848,-93.2223",
            "end": "geo:32.1161,-110.9410",
            "distanceMeters": "2087000.0",
            "topCandidate": { "type": "flying" }
          }
        }
      ]
      ''';
      final parsed = TimelineJsonParser.parseJsonString(sample);
      expect(parsed.detectedFormat, contains('iOS'));
      expect(parsed.visits.length, 1);
      expect(parsed.visits.first.isHome, isTrue);
      expect(parsed.activities.length, 1);
      expect(parsed.activities.first.mode, TravelMode.flight);
      expect(parsed.activities.first.distanceKm, closeTo(2087.0, 1.0));
    });

    test('parses Android on-device semanticSegments JSON', () {
      const sample = '''
      {
        "semanticSegments": [
          {
            "startTime": "2025-06-01T09:00:00.000Z",
            "endTime": "2025-06-01T10:00:00.000Z",
            "visit": {
              "topCandidate": {
                "semanticType": "HOME",
                "placeLocation": { "latLng": "37.7749°, -122.4194°" }
              }
            }
          },
          {
            "startTime": "2025-06-01T10:00:00.000Z",
            "endTime": "2025-06-01T12:00:00.000Z",
            "activity": {
              "start": { "latLng": "37.6213°, -122.3790°" },
              "end": { "latLng": "33.9416°, -118.4085°" },
              "distanceMeters": 543000,
              "topCandidate": { "type": "FLYING" }
            }
          }
        ]
      }
      ''';
      final parsed = TimelineJsonParser.parseJsonString(sample);
      expect(parsed.detectedFormat, contains('Android'));
      expect(parsed.visits.first.isHome, isTrue);
      expect(parsed.activities.first.mode, TravelMode.flight);
    });

    test('parses legacy Takeout Semantic timelineObjects JSON', () {
      const sample = '''
      {
        "timelineObjects": [
          {
            "placeVisit": {
              "location": {
                "latitudeE7": 407128000,
                "longitudeE7": -74006000,
                "semanticType": "TYPE_HOME"
              },
              "duration": {
                "startTimestamp": "2024-03-01T08:00:00Z",
                "endTimestamp": "2024-03-01T10:00:00Z"
              }
            }
          },
          {
            "activitySegment": {
              "startLocation": { "latitudeE7": 407128000, "longitudeE7": -74006000 },
              "endLocation": { "latitudeE7": 388977000, "longitudeE7": -77036500 },
              "duration": {
                "startTimestamp": "2024-03-01T10:00:00Z",
                "endTimestamp": "2024-03-01T13:00:00Z"
              },
              "distance": 362000,
              "activityType": "IN_TRAIN"
            }
          }
        ]
      }
      ''';
      final parsed = TimelineJsonParser.parseJsonString(sample);
      expect(parsed.detectedFormat, contains('Takeout'));
      expect(parsed.activities.first.mode, TravelMode.train);
    });

    test('parses legacy Takeout Records.json', () {
      const sample = '''
      {
        "locations": [
          { "latitudeE7": 377749000, "longitudeE7": -1224194000, "timestamp": "2023-05-01T08:00:00Z" },
          { "latitudeE7": 340522000, "longitudeE7": -1182437000, "timestamp": "2023-05-01T10:00:00Z" }
        ]
      }
      ''';
      final parsed = TimelineJsonParser.parseJsonString(sample);
      expect(parsed.detectedFormat, contains('Records'));
      expect(parsed.activities.length, 1);
      expect(parsed.activities.first.distanceKm, greaterThan(500));
    });
  });

  group('RouteGeometry', () {
    test('generates smooth flight arc and samples head position', () {
      final arc = RouteGeometry.generateFlightArc(
        const LatLng(44.8848, -93.2223),
        const LatLng(32.1161, -110.9410),
      );
      expect(arc.length, greaterThan(20));
      final mid = RouteGeometry.sampleAtProgress(arc, 0.5);
      expect(mid.visiblePoints.length, greaterThan(5));
      expect(mid.headPosition.latitude, inInclusiveRange(32.0, 45.0));
    });
  });

  group('TripBuilder End-to-End', () {
    test('builds demo 2026 journey with unlocked US, Japan, and India territories', () {
      final bytes = File('assets/sample/demo_timeline.json').readAsBytesSync();
      final raw = TimelineJsonParser.parseBytes(
        bytes,
        fileName: 'demo_timeline.json',
      );
      final dataset = TripBuilder.build(
        raw: raw,
        geo: geo,
        sourceName: 'Demo 2026',
      );

      expect(dataset.availableYears, contains(2026));
      final b2026 = dataset.bundleFor(2026)!;
      expect(b2026.homeBase.stateName, 'Minnesota');
      expect(b2026.trips.length, greaterThanOrEqualTo(4));
      expect(b2026.allCountryIds.length, greaterThanOrEqualTo(3)); // US, JP, IN
      expect(b2026.allStateIds.length, greaterThanOrEqualTo(8));
      expect(b2026.totalModeCounts[TravelMode.flight], greaterThan(5));
      expect(b2026.totalModeCounts[TravelMode.drive], greaterThan(2));
      expect(b2026.totalModeCounts[TravelMode.train], greaterThanOrEqualTo(2));
      expect(
        b2026.totalModeCounts[TravelMode.motorcycle],
        greaterThanOrEqualTo(1),
      );
    });

    test('parses real Timeline.json cleanly when REAL_TIMELINE_PATH is set', () {
      final realPath = Platform.environment['REAL_TIMELINE_PATH'];
      if (realPath == null || realPath.isEmpty) return;
      final realFile = File(realPath);
      if (!realFile.existsSync()) return;

      final sw = Stopwatch()..start();
      final bytes = realFile.readAsBytesSync();
      final raw = TimelineJsonParser.parseBytes(bytes, fileName: 'Timeline.json');
      final dataset = TripBuilder.build(
        raw: raw,
        geo: geo,
        sourceName: 'Timeline.json',
      );
      sw.stop();

      expect(dataset.availableYears.length, greaterThanOrEqualTo(10));
      final allTime = dataset.bundleFor(null)!;
      expect(allTime.trips, isNotEmpty);
      expect(allTime.allStateIds.length, greaterThanOrEqualTo(2));
      expect(allTime.allCountryIds.length, greaterThanOrEqualTo(1));
      // Print quick summary for verification log
      // ignore: avoid_print
      print(
        'Real 21.7MB Timeline.json processed in ${sw.elapsedMilliseconds}ms: '
        'years=${dataset.availableYears.first}-${dataset.availableYears.last}, '
        'allTimeTrips=${allTime.trips.length}, '
        'states=${allTime.allStateIds.length}, '
        'countries=${allTime.allCountryIds.length}, '
        'modes=${allTime.totalModeCounts}',
      );
    });

    test('round-trips TimelineDataset JSON, km/mi units, city search & custom date filter', () {
      final bytes = File('assets/sample/demo_timeline.json').readAsBytesSync();
      final raw = TimelineJsonParser.parseBytes(bytes, fileName: 'demo_timeline.json');
      final original = TripBuilder.build(raw: raw, geo: geo, sourceName: 'Demo 2026');

      // JSON round-trip for local caching
      final restored = TimelineDataset.fromJson(original.toJson());
      expect(restored.sourceName, original.sourceName);
      expect(restored.availableYears, original.availableYears);
      expect(restored.bundleFor(2026)!.trips.length, original.bundleFor(2026)!.trips.length);

      // Offline city search & US state count
      expect(geo.totalStatesForCountry('US'), 50);
      final tokyoHits = geo.searchCities('Tokyo');
      expect(tokyoHits, isNotEmpty);
      expect(tokyoHits.first.name, 'Tokyo');

      // km / mi formatting & custom date range filtering (Nov 2026 Japan/India trip)
      final sKm = TimelineState(
        status: TimelineLoadStatus.ready,
        dataset: restored,
        selectedYear: 2026,
        useMiles: false,
      );
      final sMi = sKm.copyWith(useMiles: true);
      expect(sKm.formatDistance(1000), '1,000 km');
      expect(sMi.formatDistance(1000), '621 mi');

      final filtered = sKm.copyWith(
        customStartDate: DateTime(2026, 11, 1),
        customEndDate: DateTime(2026, 11, 15),
      );
      expect(filtered.hasCustomDateRange, isTrue);
      expect(filtered.trips.length, lessThan(sKm.trips.length));
      expect(filtered.trips, isNotEmpty);
    });
  });
}
