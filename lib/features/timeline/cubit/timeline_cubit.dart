import 'package:code_store_file_import/code_store_file_import.dart';
import 'package:code_store_geo/code_store_geo.dart';
import 'package:flutter/services.dart' show HapticFeedback, rootBundle;
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/config/app_constants.dart';
import '../data/timeline_json_parser.dart';
import '../data/trip_builder.dart';
import '../models/geo_territory.dart';
import '../models/travel_trip.dart';
import 'timeline_state.dart';

class _CachedTimelinePayload {
  final TimelineDataset dataset;
  final int? selectedYear;
  final bool useMiles;
  final Set<String> excludedTerritoryIds;
  final HomeBaseInfo? homeBaseOverride;

  const _CachedTimelinePayload({
    required this.dataset,
    required this.selectedYear,
    required this.useMiles,
    required this.excludedTerritoryIds,
    this.homeBaseOverride,
  });

  Map<String, dynamic> toJson() => {
    'v': 1,
    'ds': dataset.toJson(),
    'sy': selectedYear,
    'mi': useMiles,
    'ex': excludedTerritoryIds.toList(),
    if (homeBaseOverride != null) 'hbo': homeBaseOverride!.toJson(),
  };

  factory _CachedTimelinePayload.fromJson(Map<String, dynamic> map) =>
      _CachedTimelinePayload(
        dataset: TimelineDataset.fromJson(map['ds'] as Map<String, dynamic>),
        selectedYear: map['sy'] as int?,
        useMiles: (map['mi'] as bool?) ?? false,
        excludedTerritoryIds: ((map['ex'] as List<dynamic>?) ?? const [])
            .cast<String>()
            .toSet(),
        homeBaseOverride: map['hbo'] != null
            ? HomeBaseInfo.fromJson(map['hbo'] as Map<String, dynamic>)
            : null,
      );
}

class TimelineCubit extends Cubit<TimelineState> {
  final GeoTerritoryIndex _geoIndex;
  final IFileImportService _fileImport;
  final LocalJsonCacheService<_CachedTimelinePayload> _cache;

  String? _countriesJson;
  String? _statesJson;
  String? _placesJson;

  final Set<String> _announcedUnlocks = {};
  double _unlockToastRemainingSec = 0.0;

  TimelineCubit(
    this._geoIndex, {
    IFileImportService? fileImport,
  }) : _fileImport = fileImport ?? FileImportService(),
       _cache = LocalJsonCacheService<_CachedTimelinePayload>(
         fileName: 'roamline_cached_timeline_v1.json',
         toJson: (v) => v.toJson(),
         fromJson: _CachedTimelinePayload.fromJson,
       ),
       super(const TimelineState());

  GeoTerritoryIndex get geoIndex => _geoIndex;

  Future<void> initialize() async {
    try {
      await _ensureGeoAssetsLoaded();
      final cached = await _cache.load();
      if (cached != null && cached.dataset.yearBundles.isNotEmpty) {
        emit(
          state.copyWith(
            geoReady: true,
            status: TimelineLoadStatus.ready,
            dataset: cached.dataset,
            selectedYear: cached.selectedYear,
            setSelectedYearNull: cached.selectedYear == null,
            useMiles: cached.useMiles,
            excludedTerritoryIds: cached.excludedTerritoryIds,
            homeBaseOverride: cached.homeBaseOverride,
            isCachedLocal: true,
            isIntroPhase: true,
            introProgress: 0.0,
            currentTripIndex: 0,
            currentLegIndex: 0,
            legProgress: 0.0,
            isFinished: false,
            isPlaying: true,
          ),
        );
      } else {
        emit(state.copyWith(geoReady: true));
      }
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

  Future<void> _persistSnapshot() async {
    final ds = state.dataset;
    if (ds == null) return;
    await _cache.save(
      _CachedTimelinePayload(
        dataset: ds,
        selectedYear: state.selectedYear,
        useMiles: state.useMiles,
        excludedTerritoryIds: state.excludedTerritoryIds,
        homeBaseOverride: state.homeBaseOverride,
      ),
    );
  }

  Future<void> pickAndSyncTimelineFile() async {
    try {
      final picked = await _fileImport.pickFile(
        allowedExtensions: const ['json', 'zip'],
      );
      if (picked == null) return;
      await syncFromBytes(
        picked.bytes,
        sourceName: picked.name,
        persistLocally: true,
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: TimelineLoadStatus.error,
          errorMessage: 'File import failed: $e',
        ),
      );
    }
  }

  Future<void> loadDemoTimeline() async {
    try {
      final data = await rootBundle.load(AppConstants.demoTimelineAsset);
      final bytes = data.buffer.asUint8List();
      await syncFromBytes(
        bytes,
        sourceName: 'Demo 2026 Journey',
        persistLocally: false,
      );
    } catch (e) {
      emit(
        state.copyWith(
          status: TimelineLoadStatus.error,
          errorMessage: 'Could not load demo timeline: $e',
        ),
      );
    }
  }

  Future<void> syncFromBytes(
    Uint8List bytes, {
    required String sourceName,
    bool persistLocally = true,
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

      final dataset = await _fileImport.runOffMainThread(() {
        final isoGeo = GeoTerritoryIndex()
          ..loadFromJsonStrings(
            countriesJson: countriesJson,
            statesJson: statesJson,
            placesJson: placesJson,
          );
        final raw = TimelineJsonParser.parseBytes(bytes, fileName: sourceName);
        return TripBuilder.build(
          raw: raw,
          geo: isoGeo,
          sourceName: sourceName,
        );
      });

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
          clearCustomDateRange: true,
          clearHomeBaseOverride: true,
          excludedTerritoryIds: const {},
          isCachedLocal: persistLocally,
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

      if (persistLocally) {
        await _persistSnapshot();
      }
    } catch (e) {
      emit(
        state.copyWith(
          status: TimelineLoadStatus.error,
          errorMessage: e.toString().replaceFirst('FormatException: ', ''),
        ),
      );
    }
  }

  void selectYear(int? year) {
    if (state.dataset == null) return;
    _announcedUnlocks.clear();
    emit(
      state.copyWith(
        selectedYear: year,
        setSelectedYearNull: year == null,
        clearCustomDateRange: true,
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
    if (state.isCachedLocal) _persistSnapshot();
  }

  void setCustomDateRange(DateTime start, DateTime end) {
    if (state.dataset == null) return;
    _announcedUnlocks.clear();
    emit(
      state.copyWith(
        customStartDate: start,
        customEndDate: end,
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

  void clearCustomDateRange() {
    if (!state.hasCustomDateRange) return;
    _announcedUnlocks.clear();
    emit(
      state.copyWith(
        clearCustomDateRange: true,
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

  void setHomeBaseFromCity(OfflineCity city) {
    final loc = LatLng(city.lat, city.lng);
    final st = _geoIndex.lookupState(loc);
    final cn = _geoIndex.lookupCountry(loc);
    final info = HomeBaseInfo(
      location: loc,
      cityName: city.name,
      stateName: st?.name ?? city.stateName,
      countryName: cn?.name ?? st?.countryName ?? '',
      countryIso2: cn?.iso2 ?? st?.iso2 ?? city.iso2,
      stateId: st?.id,
      countryId: cn?.id,
    );
    emit(state.copyWith(homeBaseOverride: info));
    if (state.isCachedLocal) _persistSnapshot();
  }

  void clearHomeBaseOverride() {
    emit(state.copyWith(clearHomeBaseOverride: true));
    if (state.isCachedLocal) _persistSnapshot();
  }

  void toggleDistanceUnit() {
    HapticFeedback.selectionClick();
    emit(state.copyWith(useMiles: !state.useMiles));
    if (state.isCachedLocal) _persistSnapshot();
  }

  void advanceFrame(double dtSeconds, {bool silent = false}) {
    if ((!state.isPlaying && !silent) ||
        state.status != TimelineLoadStatus.ready) {
      return;
    }
    final trips = state.trips;
    if (trips.isEmpty) {
      emit(state.copyWith(isPlaying: false, isIntroPhase: true));
      return;
    }

    final speed = state.speedMultiplier;

    if (state.isIntroPhase) {
      const introDurationSec = 1.6;
      final nextIntro =
          state.introProgress + (dtSeconds * speed) / introDurationSec;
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

    final legDurationSec = leg.mode.name == 'flight' ? 1.85 : 1.2;
    final nextProgress =
        state.legProgress + (dtSeconds * speed) / legDurationSec;

    // Auto-dismiss unlock toast cleanly after 2.2s so it never gets stuck onscreen
    TerritoryUnlockEvent? toast = state.activeUnlockToast;
    bool clearToastNow = false;
    if (toast != null) {
      _unlockToastRemainingSec -= dtSeconds;
      if (_unlockToastRemainingSec <= 0) {
        toast = null;
        clearToastNow = true;
      }
    }

    if (nextProgress >= 0.78 && trip.newlyUnlocked.isNotEmpty) {
      for (final u in trip.newlyUnlocked) {
        if (state.excludedTerritoryIds.contains(u.territoryId)) continue;
        if (_announcedUnlocks.add(u.territoryId)) {
          toast = u;
          clearToastNow = false;
          _unlockToastRemainingSec = 2.2;
          if (!silent) HapticFeedback.mediumImpact();
          break;
        }
      }
    }

    if (nextProgress < 1.0) {
      emit(
        state.copyWith(
          legProgress: nextProgress,
          activeUnlockToast: toast,
          clearUnlockToast: clearToastNow,
        ),
      );
      return;
    }

    if (state.currentLegIndex + 1 < trip.legs.length) {
      emit(
        state.copyWith(
          currentLegIndex: state.currentLegIndex + 1,
          legProgress: 0.0,
          activeUnlockToast: toast,
          clearUnlockToast: clearToastNow,
        ),
      );
      return;
    }

    if (state.currentTripIndex + 1 < trips.length) {
      emit(
        state.copyWith(
          currentTripIndex: state.currentTripIndex + 1,
          currentLegIndex: 0,
          legProgress: 0.0,
          activeUnlockToast: toast,
          clearUnlockToast: clearToastNow,
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        legProgress: 1.0,
        isFinished: true,
        isPlaying: false,
        activeUnlockToast: toast,
        clearUnlockToast: clearToastNow,
      ),
    );
  }

  /// Computes total duration (seconds) at 1x speed for all trips in the active window.
  double estimateTotalReplaySecondsAt1x() {
    double total = 1.6; // Intro splash
    for (final trip in state.trips) {
      for (final leg in trip.legs) {
        total += leg.mode.name == 'flight' ? 1.85 : 1.2;
      }
    }
    return total;
  }

  void beginExportMode({
    required String label,
    bool startFromBeginning = true,
    double? overrideSpeed,
  }) {
    _announcedUnlocks.clear();
    emit(
      state.copyWith(
        isExporting: true,
        exportProgress: 0.02,
        exportLabel: label,
        isPlaying: false,
        cleanRecordMode: true,
        followCamera: true,
        speedMultiplier: overrideSpeed ?? state.speedMultiplier,
        isIntroPhase: startFromBeginning ? true : state.isIntroPhase,
        introProgress: startFromBeginning ? 0.0 : state.introProgress,
        currentTripIndex: startFromBeginning ? 0 : state.currentTripIndex,
        currentLegIndex: startFromBeginning ? 0 : state.currentLegIndex,
        legProgress: startFromBeginning ? 0.0 : state.legProgress,
        isFinished: startFromBeginning ? false : state.isFinished,
        clearUnlockToast: startFromBeginning,
      ),
    );
  }

  void updateExportProgress(double progress, {String? label}) {
    emit(
      state.copyWith(
        exportProgress: progress.clamp(0.0, 1.0),
        exportLabel: label ?? state.exportLabel,
      ),
    );
  }

  void endExportMode({
    required bool restoreCleanMode,
    required double restoreSpeed,
  }) {
    emit(
      state.copyWith(
        isExporting: false,
        exportProgress: 0.0,
        exportLabel: '',
        cleanRecordMode: restoreCleanMode,
        speedMultiplier: restoreSpeed,
      ),
    );
  }

  void jumpToSummaryState() {
    emit(
      state.copyWith(
        isIntroPhase: false,
        isFinished: true,
        isPlaying: false,
        legProgress: 1.0,
        clearUnlockToast: true,
      ),
    );
  }

  void togglePlayPause() {
    if (state.status != TimelineLoadStatus.ready) return;
    HapticFeedback.selectionClick();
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
    HapticFeedback.selectionClick();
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
    HapticFeedback.selectionClick();
    final next = switch (state.speedMultiplier) {
      < 1.5 => 2.0,
      < 3.0 => 4.0,
      _ => 1.0,
    };
    emit(state.copyWith(speedMultiplier: next));
  }

  void toggleFollowCamera() {
    HapticFeedback.selectionClick();
    emit(state.copyWith(followCamera: !state.followCamera));
  }

  void toggleCleanRecordMode() {
    HapticFeedback.selectionClick();
    emit(state.copyWith(cleanRecordMode: !state.cleanRecordMode));
  }

  void clearUnlockToast() {
    emit(state.copyWith(clearUnlockToast: true));
  }

  void toggleExcludeCountry(String countryId) {
    HapticFeedback.selectionClick();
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
    if (state.isCachedLocal) _persistSnapshot();
  }

  void toggleExcludeState(String stateId) {
    HapticFeedback.selectionClick();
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
    if (state.isCachedLocal) _persistSnapshot();
  }

  void restoreAllExcludedTerritories() {
    HapticFeedback.selectionClick();
    emit(state.copyWith(excludedTerritoryIds: const {}));
    if (state.isCachedLocal) _persistSnapshot();
  }

  Future<void> clearSavedDataAndReset() async {
    await _cache.clear();
    _announcedUnlocks.clear();
    emit(
      TimelineState(
        status: TimelineLoadStatus.idle,
        geoReady: state.geoReady,
        useMiles: state.useMiles,
      ),
    );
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
