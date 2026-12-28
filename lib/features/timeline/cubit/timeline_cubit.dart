import 'dart:isolate';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/app_constants.dart';
import '../data/geo_territory_index.dart';
import '../data/timeline_json_parser.dart';
import '../data/trip_builder.dart';
import '../models/geo_territory.dart';
import '../models/travel_trip.dart';
import 'timeline_state.dart';

class TimelineCubit extends Cubit<TimelineState> {
  final GeoTerritoryIndex _geoIndex;

  // Cached raw asset strings so background isolates can build their own fast index.
  String? _countriesJson;
  String? _statesJson;
  String? _placesJson;

  final Set<String> _announcedUnlocks = {};

  TimelineCubit(this._geoIndex) : super(const TimelineState());

  GeoTerritoryIndex get geoIndex => _geoIndex;

  Future<void> initialize() async {
    try {
      await _ensureGeoAssetsLoaded();
      emit(state.copyWith(geoReady: true));
    } catch (e) {
      emit(
        state.copyWith(
          status: TimelineLoadStatus.error,
          errorMessage: 'Failed to load offline world map data: $e',
        ),
      );
    }
  }

  Future<void> _ensureGeoAssetsLoaded() async {
    if (_countriesJson != null && _geoIndex.isLoaded) return;
    final results = await Future.wait([
      rootBundle.loadString(AppConstants.countriesAsset),
      rootBundle.loadString(AppConstants.statesAsset),
      rootBundle.loadString(AppConstants.placesAsset),
    ]);
    _countriesJson = results[0];
    _statesJson = results[1];
    _placesJson = results[2];

    if (!_geoIndex.isLoaded) {
      _geoIndex.loadFromJsonStrings(
        countriesJson: _countriesJson!,
        statesJson: _statesJson!,
        placesJson: _placesJson!,
      );
    }
  }

  /// Opens the native file picker for `.json` or `.zip` Google Maps Timeline files.
  Future<void> pickAndSyncTimelineFile() async {
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['json', 'zip'],
      );
      if (picked == null) return;

      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) {
        emit(
          state.copyWith(
            status: TimelineLoadStatus.error,
            errorMessage: 'The selected file is empty.',
          ),
        );
        return;
      }

      await syncFromBytes(bytes, sourceName: picked.name);
    } catch (e) {
      emit(
        state.copyWith(
          status: TimelineLoadStatus.error,
          errorMessage: 'File import failed: $e',
        ),
      );
    }
  }

  /// Loads the bundled multi-trip 2026 demo timeline for instant preview.
  Future<void> loadDemoTimeline() async {
    try {
      final data = await rootBundle.load(AppConstants.demoTimelineAsset);
      final bytes = data.buffer.asUint8List();
      await syncFromBytes(bytes, sourceName: 'Demo 2026 Journey');
    } catch (e) {
      emit(
        state.copyWith(
          status: TimelineLoadStatus.error,
          errorMessage: 'Could not load demo timeline: $e',
        ),
      );
    }
  }

  /// Parses & analyzes raw Google Maps Timeline bytes off the UI thread.
  Future<void> syncFromBytes(
    Uint8List bytes, {
    required String sourceName,
  }) async {
    emit(
      state.copyWith(
        status: TimelineLoadStatus.syncing,
        syncMessage: 'Reading $sourceName…',
        clearError: true,
        isPlaying: false,
      ),
    );

    try {
      await _ensureGeoAssetsLoaded();

      emit(
        state.copyWith(
          syncMessage: 'Mapping trips, airports & unlocking territories…',
        ),
      );

      final countriesJson = _countriesJson!;
      final statesJson = _statesJson!;
      final placesJson = _placesJson!;

      final TimelineDataset dataset;
      if (kIsWeb) {
        final raw = TimelineJsonParser.parseBytes(bytes, fileName: sourceName);
        dataset = TripBuilder.build(
          raw: raw,
          geo: _geoIndex,
          sourceName: sourceName,
        );
      } else {
        dataset = await Isolate.run(() {
          final isoGeo = GeoTerritoryIndex()
            ..loadFromJsonStrings(
              countriesJson: countriesJson,
              statesJson: statesJson,
              placesJson: placesJson,
            );
          final raw = TimelineJsonParser.parseBytes(
            bytes,
            fileName: sourceName,
          );
          return TripBuilder.build(
            raw: raw,
            geo: isoGeo,
            sourceName: sourceName,
          );
        });
      }

      if (dataset.yearBundles.isEmpty) {
        emit(
          state.copyWith(
            status: TimelineLoadStatus.error,
            errorMessage:
                'No travel history points were found in $sourceName.',
          ),
        );
        return;
      }

      // Default to the most recent year that actually has trips; fallback to All Time.
      int? initialYear;
      for (final y in dataset.availableYears) {
        if ((dataset.bundleFor(y)?.trips.isNotEmpty ?? false)) {
          initialYear = y;
          break;
        }
      }

      _announcedUnlocks.clear();
      emit(
        state.copyWith(
          status: TimelineLoadStatus.ready,
          geoReady: true,
          dataset: dataset,
          selectedYear: initialYear,
          setSelectedYearNull: initialYear == null,
          isIntroPhase: true,
          introProgress: 0.0,
          currentTripIndex: 0,
          currentLegIndex: 0,
          legProgress: 0.0,
          isFinished: false,
          isPlaying: true,
          clearUnlockToast: true,
        ),
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: TimelineLoadStatus.error,
          errorMessage: e.toString().replaceFirst('FormatException: ', ''),
        ),
      );
    }
  }

  /// Switches between years (e.g., 2026, 2025, ..., or `null` for All Time).
  void selectYear(int? year) {
    if (state.dataset == null) return;
    _announcedUnlocks.clear();
    emit(
      state.copyWith(
        selectedYear: year,
        setSelectedYearNull: year == null,
        isIntroPhase: true,
        introProgress: 0.0,
        currentTripIndex: 0,
        currentLegIndex: 0,
        legProgress: 0.0,
        isFinished: false,
        isPlaying: true,
        clearUnlockToast: true,
      ),
    );
  }

  /// Called on each frame (~60fps) by the screen's Ticker while `isPlaying` is true.
  void advanceFrame(double dtSeconds) {
    if (!state.isPlaying || state.status != TimelineLoadStatus.ready) return;
    final trips = state.trips;
    if (trips.isEmpty) {
      emit(state.copyWith(isPlaying: false, isIntroPhase: true));
      return;
    }

    final speed = state.speedMultiplier;

    // 1. Brief intro splash ("My 2026 on the map") before launching Trip 1
    if (state.isIntroPhase) {
      const introDurationSec = 1.8;
      final nextIntro = state.introProgress + (dtSeconds * speed) / introDurationSec;
      if (nextIntro >= 1.0) {
        emit(
          state.copyWith(
            isIntroPhase: false,
            introProgress: 1.0,
            currentTripIndex: 0,
            currentLegIndex: 0,
            legProgress: 0.0,
          ),
        );
      } else {
        emit(state.copyWith(introProgress: nextIntro));
      }
      return;
    }

    if (state.isFinished) {
      emit(state.copyWith(isPlaying: false));
      return;
    }

    final trip = trips[state.currentTripIndex];
    final leg = trip.legs[state.currentLegIndex];

    // Smooth pacing: flights take ~1.9s, ground legs ~1.25s at 1x speed
    final legDurationSec = leg.mode.name == 'flight' ? 1.9 : 1.25;
    final nextProgress =
        state.legProgress + (dtSeconds * speed) / legDurationSec;

    // Check if an unlock toast should fire upon arriving at destination (>=0.82)
    TerritoryUnlockEvent? toast = state.activeUnlockToast;
    if (nextProgress >= 0.82 && trip.newlyUnlocked.isNotEmpty) {
      for (final u in trip.newlyUnlocked) {
        if (state.excludedTerritoryIds.contains(u.territoryId)) continue;
        if (_announcedUnlocks.add(u.territoryId)) {
          toast = u;
          break;
        }
      }
    }

    if (nextProgress < 1.0) {
      emit(state.copyWith(legProgress: nextProgress, activeUnlockToast: toast));
      return;
    }

    // Advance to next leg in current trip
    if (state.currentLegIndex + 1 < trip.legs.length) {
      emit(
        state.copyWith(
          currentLegIndex: state.currentLegIndex + 1,
          legProgress: 0.0,
          activeUnlockToast: toast,
        ),
      );
      return;
    }

    // Advance to next trip
    if (state.currentTripIndex + 1 < trips.length) {
      emit(
        state.copyWith(
          currentTripIndex: state.currentTripIndex + 1,
          currentLegIndex: 0,
          legProgress: 0.0,
          activeUnlockToast: toast,
        ),
      );
      return;
    }

    // Finished all trips!
    emit(
      state.copyWith(
        legProgress: 1.0,
        isFinished: true,
        isPlaying: false,
        activeUnlockToast: toast,
      ),
    );
  }

  void togglePlayPause() {
    if (state.status != TimelineLoadStatus.ready) return;
    if (state.isFinished) {
      replay();
      return;
    }
    emit(state.copyWith(isPlaying: !state.isPlaying));
  }

  void replay() {
    if (state.status != TimelineLoadStatus.ready) return;
    _announcedUnlocks.clear();
    emit(
      state.copyWith(
        isIntroPhase: true,
        introProgress: 0.0,
        currentTripIndex: 0,
        currentLegIndex: 0,
        legProgress: 0.0,
        isFinished: false,
        isPlaying: true,
        clearUnlockToast: true,
      ),
    );
  }

  void jumpToTrip(int tripIndex) {
    final trips = state.trips;
    if (trips.isEmpty) return;
    final clamped = tripIndex.clamp(0, trips.length - 1);
    emit(
      state.copyWith(
        isIntroPhase: false,
        introProgress: 1.0,
        currentTripIndex: clamped,
        currentLegIndex: 0,
        legProgress: 0.0,
        isFinished: false,
        clearUnlockToast: true,
      ),
    );
  }

  void cycleSpeed() {
    final next = switch (state.speedMultiplier) {
      < 1.5 => 2.0,
      < 3.0 => 4.0,
      _ => 1.0,
    };
    emit(state.copyWith(speedMultiplier: next));
  }

  void toggleFollowCamera() {
    emit(state.copyWith(followCamera: !state.followCamera));
  }

  void toggleCleanRecordMode() {
    emit(state.copyWith(cleanRecordMode: !state.cleanRecordMode));
  }

  void clearUnlockToast() {
    emit(state.copyWith(clearUnlockToast: true));
  }

  /// Toggles whether a country (and all of its states) is hidden/excluded as a
  /// border or layover mistake.
  void toggleExcludeCountry(String countryId) {
    final next = Set<String>.from(state.excludedTerritoryIds);
    final country = _geoIndex.countryById(countryId);
    final iso = country?.iso2.toUpperCase();
    final bundle = state.activeBundle;

    final childStateIds = <String>[];
    if (iso != null && iso.isNotEmpty && bundle != null) {
      for (final sid in bundle.allStateIds) {
        final st = _geoIndex.stateById(sid);
        if (st != null && st.iso2.toUpperCase() == iso) {
          childStateIds.add(sid);
        }
      }
    }

    if (next.contains(countryId)) {
      next.remove(countryId);
      next.removeAll(childStateIds);
    } else {
      next.add(countryId);
      next.addAll(childStateIds);
    }

    final clearToast =
        state.activeUnlockToast != null &&
        next.contains(state.activeUnlockToast!.territoryId);
    emit(
      state.copyWith(
        excludedTerritoryIds: next,
        clearUnlockToast: clearToast,
      ),
    );
  }

  /// Toggles whether a single state/province is hidden/excluded as a mistake.
  void toggleExcludeState(String stateId) {
    final next = Set<String>.from(state.excludedTerritoryIds);
    if (next.contains(stateId)) {
      next.remove(stateId);
    } else {
      next.add(stateId);
    }
    final clearToast =
        state.activeUnlockToast != null &&
        next.contains(state.activeUnlockToast!.territoryId);
    emit(
      state.copyWith(
        excludedTerritoryIds: next,
        clearUnlockToast: clearToast,
      ),
    );
  }

  void restoreAllExcludedTerritories() {
    emit(state.copyWith(excludedTerritoryIds: const {}));
  }

  void resetToUpload() {
    _announcedUnlocks.clear();
    emit(
      TimelineState(
        status: TimelineLoadStatus.idle,
        geoReady: state.geoReady,
      ),
    );
  }
}
