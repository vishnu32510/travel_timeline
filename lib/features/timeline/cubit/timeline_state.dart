import 'package:equatable/equatable.dart';

import '../models/geo_territory.dart';
import '../models/travel_mode.dart';
import '../models/travel_trip.dart';

enum TimelineLoadStatus { idle, syncing, ready, error }

class TimelineState extends Equatable {
  final TimelineLoadStatus status;
  final String syncMessage;
  final String? errorMessage;
  final bool geoReady;
  final TimelineDataset? dataset;
  final int? selectedYear;

  // Playback cursor
  final bool isPlaying;
  final bool isIntroPhase;
  final double introProgress; // 0.0 -> 1.0 during "My 2026 on the map"
  final int currentTripIndex;
  final int currentLegIndex;
  final double legProgress; // 0.0 -> 1.0 along current leg
  final double speedMultiplier;
  final bool followCamera;
  final bool cleanRecordMode;
  final bool isFinished;

  // Live unlock toast & user-excluded (mistake/layover) territories
  final TerritoryUnlockEvent? activeUnlockToast;
  final Set<String> excludedTerritoryIds;

  const TimelineState({
    this.status = TimelineLoadStatus.idle,
    this.syncMessage = '',
    this.errorMessage,
    this.geoReady = false,
    this.dataset,
    this.selectedYear,
    this.isPlaying = false,
    this.isIntroPhase = true,
    this.introProgress = 0.0,
    this.currentTripIndex = 0,
    this.currentLegIndex = 0,
    this.legProgress = 0.0,
    this.speedMultiplier = 1.0,
    this.followCamera = true,
    this.cleanRecordMode = false,
    this.isFinished = false,
    this.activeUnlockToast,
    this.excludedTerritoryIds = const {},
  });

  TimelineYearBundle? get activeBundle => dataset?.bundleFor(selectedYear);

  List<TravelTrip> get trips => activeBundle?.trips ?? const [];

  TravelTrip? get activeTrip {
    if (isIntroPhase || trips.isEmpty) return null;
    final idx = currentTripIndex.clamp(0, trips.length - 1);
    return trips[idx];
  }

  TravelLeg? get activeLeg {
    final trip = activeTrip;
    if (trip == null || trip.legs.isEmpty) return null;
    final idx = currentLegIndex.clamp(0, trip.legs.length - 1);
    return trip.legs[idx];
  }

  /// Overall progress within the current trip (0.0 -> 1.0) for the segmented progress bar.
  double get currentTripProgress {
    if (isIntroPhase) return 0.0;
    if (isFinished) return 1.0;
    final trip = activeTrip;
    if (trip == null || trip.legs.isEmpty) return 0.0;
    return ((currentLegIndex + legProgress) / trip.legs.length).clamp(0.0, 1.0);
  }

  /// Cumulative distance (km) smoothly animated up to the current playhead.
  double get liveDistanceKm {
    final bundle = activeBundle;
    if (bundle == null || isIntroPhase || trips.isEmpty) return 0.0;
    if (isFinished) return bundle.totalDistanceKm;

    double sum = 0.0;
    for (int t = 0; t < trips.length; t++) {
      final trip = trips[t];
      if (t < currentTripIndex) {
        sum += trip.distanceKm;
      } else if (t == currentTripIndex) {
        for (int l = 0; l < trip.legs.length; l++) {
          if (l < currentLegIndex) {
            sum += trip.legs[l].distanceKm;
          } else if (l == currentLegIndex) {
            sum += trip.legs[l].distanceKm * legProgress;
          }
        }
        break;
      }
    }
    return sum;
  }

  /// Live counts for each [TravelMode] encountered up to the current playhead.
  Map<TravelMode, int> get liveModeCounts {
    if (isIntroPhase || trips.isEmpty) return const {};
    final counts = <TravelMode, int>{};

    for (int t = 0; t < trips.length; t++) {
      if (!isFinished && t > currentTripIndex) break;
      final trip = trips[t];
      for (int l = 0; l < trip.legs.length; l++) {
        if (!isFinished && t == currentTripIndex && l > currentLegIndex) break;
        final mode = trip.legs[l].mode;
        counts[mode] = (counts[mode] ?? 0) + 1;
      }
    }
    return counts;
  }

  /// Number of trips started/completed up to the playhead.
  int get liveTripCount {
    if (isIntroPhase || trips.isEmpty) return 0;
    if (isFinished) return trips.length;
    return (currentTripIndex + 1).clamp(0, trips.length);
  }

  /// State polygon IDs unlocked up to the current animation moment (minus user exclusions).
  Set<String> get unlockedStateIds {
    final bundle = activeBundle;
    if (bundle == null) return const {};
    final ids = <String>{};
    if (bundle.homeBase.stateId != null) {
      ids.add(bundle.homeBase.stateId!);
    }
    if (isIntroPhase) {
      ids.removeAll(excludedTerritoryIds);
      return ids;
    }
    if (isFinished) {
      return bundle.allStateIds.difference(excludedTerritoryIds);
    }

    for (int t = 0; t < trips.length; t++) {
      if (t > currentTripIndex) break;
      final trip = trips[t];
      for (int l = 0; l < trip.legs.length; l++) {
        if (t == currentTripIndex && l > currentLegIndex) break;
        final leg = trip.legs[l];
        if (t == currentTripIndex && l == currentLegIndex) {
          // Unlock origin immediately; unlock destination as we arrive
          if (leg.touchedStateIds.isNotEmpty) {
            ids.add(leg.touchedStateIds.first);
          }
          if (legProgress >= 0.8) {
            ids.addAll(leg.touchedStateIds);
          }
        } else {
          ids.addAll(leg.touchedStateIds);
        }
      }
    }
    ids.removeAll(excludedTerritoryIds);
    return ids;
  }

  /// Country polygon IDs unlocked up to the current animation moment (minus user exclusions).
  Set<String> get unlockedCountryIds {
    final bundle = activeBundle;
    if (bundle == null) return const {};
    final ids = <String>{};
    if (bundle.homeBase.countryId != null) {
      ids.add(bundle.homeBase.countryId!);
    }
    if (isIntroPhase) {
      ids.removeAll(excludedTerritoryIds);
      return ids;
    }
    if (isFinished) {
      return bundle.allCountryIds.difference(excludedTerritoryIds);
    }

    for (int t = 0; t < trips.length; t++) {
      if (t > currentTripIndex) break;
      final trip = trips[t];
      for (int l = 0; l < trip.legs.length; l++) {
        if (t == currentTripIndex && l > currentLegIndex) break;
        final leg = trip.legs[l];
        if (t == currentTripIndex && l == currentLegIndex) {
          if (leg.touchedCountryIds.isNotEmpty) {
            ids.add(leg.touchedCountryIds.first);
          }
          if (legProgress >= 0.8) {
            ids.addAll(leg.touchedCountryIds);
          }
        } else {
          ids.addAll(leg.touchedCountryIds);
        }
      }
    }
    ids.removeAll(excludedTerritoryIds);
    return ids;
  }

  TimelineState copyWith({
    TimelineLoadStatus? status,
    String? syncMessage,
    String? errorMessage,
    bool clearError = false,
    bool? geoReady,
    TimelineDataset? dataset,
    bool clearDataset = false,
    int? selectedYear,
    bool setSelectedYearNull = false,
    bool? isPlaying,
    bool? isIntroPhase,
    double? introProgress,
    int? currentTripIndex,
    int? currentLegIndex,
    double? legProgress,
    double? speedMultiplier,
    bool? followCamera,
    bool? cleanRecordMode,
    bool? isFinished,
    TerritoryUnlockEvent? activeUnlockToast,
    bool clearUnlockToast = false,
    Set<String>? excludedTerritoryIds,
  }) {
    return TimelineState(
      status: status ?? this.status,
      syncMessage: syncMessage ?? this.syncMessage,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      geoReady: geoReady ?? this.geoReady,
      dataset: clearDataset ? null : (dataset ?? this.dataset),
      selectedYear: setSelectedYearNull
          ? null
          : (selectedYear ?? this.selectedYear),
      isPlaying: isPlaying ?? this.isPlaying,
      isIntroPhase: isIntroPhase ?? this.isIntroPhase,
      introProgress: introProgress ?? this.introProgress,
      currentTripIndex: currentTripIndex ?? this.currentTripIndex,
      currentLegIndex: currentLegIndex ?? this.currentLegIndex,
      legProgress: legProgress ?? this.legProgress,
      speedMultiplier: speedMultiplier ?? this.speedMultiplier,
      followCamera: followCamera ?? this.followCamera,
      cleanRecordMode: cleanRecordMode ?? this.cleanRecordMode,
      isFinished: isFinished ?? this.isFinished,
      activeUnlockToast: clearUnlockToast
          ? null
          : (activeUnlockToast ?? this.activeUnlockToast),
      excludedTerritoryIds: excludedTerritoryIds ?? this.excludedTerritoryIds,
    );
  }

  @override
  List<Object?> get props => [
    status,
    syncMessage,
    errorMessage,
    geoReady,
    dataset,
    selectedYear,
    isPlaying,
    isIntroPhase,
    introProgress,
    currentTripIndex,
    currentLegIndex,
    legProgress,
    speedMultiplier,
    followCamera,
    cleanRecordMode,
    isFinished,
    activeUnlockToast,
    excludedTerritoryIds,
  ];
}
