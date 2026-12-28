import 'package:equatable/equatable.dart';
import 'package:intl/intl.dart';

import '../models/geo_territory.dart';
import '../models/travel_mode.dart';
import '../models/travel_trip.dart';

enum TimelineLoadStatus { idle, syncing, ready, error }

class TimelineState extends Equatable {
  static const double _kmToMiles = 0.621371;

  final TimelineLoadStatus status;
  final String syncMessage;
  final String? errorMessage;
  final bool geoReady;
  final TimelineDataset? dataset;
  final int? selectedYear;

  // Filters & user overrides
  final DateTime? customStartDate;
  final DateTime? customEndDate;
  final HomeBaseInfo? homeBaseOverride;
  final bool useMiles;
  final bool isCachedLocal;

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

  // Native MP4 / PNG export status
  final bool isExporting;
  final double exportProgress;
  final String exportLabel;

  const TimelineState({
    this.status = TimelineLoadStatus.idle,
    this.syncMessage = '',
    this.errorMessage,
    this.geoReady = false,
    this.dataset,
    this.selectedYear,
    this.customStartDate,
    this.customEndDate,
    this.homeBaseOverride,
    this.useMiles = false,
    this.isCachedLocal = false,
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
    this.isExporting = false,
    this.exportProgress = 0.0,
    this.exportLabel = '',
  });

  bool get hasCustomDateRange =>
      customStartDate != null && customEndDate != null;

  String get windowLabel {
    if (hasCustomDateRange) {
      final fmt = DateFormat('MMM d, yy');
      return '${fmt.format(customStartDate!)} – ${fmt.format(customEndDate!)}';
    }
    return selectedYear == null ? 'All Time' : '$selectedYear';
  }

  /// Effective bundle applying optional Home Base override & Custom Date Range filter.
  TimelineYearBundle? get activeBundle {
    final ds = dataset;
    if (ds == null) return null;

    final base = hasCustomDateRange
        ? (ds.bundleFor(null) ?? ds.bundleFor(selectedYear))
        : ds.bundleFor(selectedYear);
    if (base == null) return null;

    final effectiveHome = homeBaseOverride ?? base.homeBase;

    if (!hasCustomDateRange) {
      if (homeBaseOverride == null) return base;
      final states = <String>{...base.allStateIds};
      final countries = <String>{...base.allCountryIds};
      if (effectiveHome.stateId != null) states.add(effectiveHome.stateId!);
      if (effectiveHome.countryId != null) {
        countries.add(effectiveHome.countryId!);
      }
      return TimelineYearBundle(
        year: base.year,
        homeBase: effectiveHome,
        trips: base.trips,
        allStateIds: states,
        allCountryIds: countries,
        totalModeCounts: base.totalModeCounts,
        totalDistanceKm: base.totalDistanceKm,
      );
    }

    // Filter trips strictly within [customStartDate, customEndDate] (inclusive)
    final startUtc = DateTime.utc(
      customStartDate!.year,
      customStartDate!.month,
      customStartDate!.day,
    );
    final endUtc = DateTime.utc(
      customEndDate!.year,
      customEndDate!.month,
      customEndDate!.day,
      23,
      59,
      59,
    );

    final filtered = <TravelTrip>[];
    final states = <String>{};
    final countries = <String>{};
    if (effectiveHome.stateId != null) states.add(effectiveHome.stateId!);
    if (effectiveHome.countryId != null) {
      countries.add(effectiveHome.countryId!);
    }
    final modeCounts = <TravelMode, int>{};
    double dist = 0;

    for (final trip in base.trips) {
      if (trip.endTime.isBefore(startUtc) || trip.startTime.isAfter(endUtc)) {
        continue;
      }
      filtered.add(
        TravelTrip(
          index: filtered.length,
          destinationTitle: trip.destinationTitle,
          originLabel: trip.originLabel,
          destinationLabel: trip.destinationLabel,
          startTime: trip.startTime,
          endTime: trip.endTime,
          distanceKm: trip.distanceKm,
          legs: trip.legs,
          focusPoint: trip.focusPoint,
          newlyUnlocked: trip.newlyUnlocked,
        ),
      );
      dist += trip.distanceKm;
      for (final leg in trip.legs) {
        modeCounts[leg.mode] = (modeCounts[leg.mode] ?? 0) + 1;
        states.addAll(leg.touchedStateIds);
        countries.addAll(leg.touchedCountryIds);
      }
    }

    return TimelineYearBundle(
      year: null,
      homeBase: effectiveHome,
      trips: filtered,
      allStateIds: states,
      allCountryIds: countries,
      totalModeCounts: modeCounts,
      totalDistanceKm: dist,
    );
  }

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

  /// True overall progress across 100% of trips & legs (0.0 -> 1.0) for MP4 export HUD.
  double get overallReplayProgress {
    if (isFinished) return 1.0;
    if (trips.isEmpty) return isIntroPhase ? introProgress : 1.0;
    int totalLegs = 0;
    int completedLegs = 0;
    for (int t = 0; t < trips.length; t++) {
      final count = trips[t].legs.length;
      totalLegs += count;
      if (!isIntroPhase && t < currentTripIndex) {
        completedLegs += count;
      } else if (!isIntroPhase && t == currentTripIndex) {
        completedLegs += currentLegIndex;
      }
    }
    if (totalLegs <= 0) return 1.0;
    if (isIntroPhase) return (introProgress * 0.04).clamp(0.0, 0.04);
    return (0.04 + ((completedLegs + legProgress) / totalLegs) * 0.92).clamp(
      0.04,
      0.96,
    );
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

  String get distanceUnit => useMiles ? 'mi' : 'km';

  double convertDistance(double km) => useMiles ? km * _kmToMiles : km;

  String formatDistance(double km) {
    final rounded = convertDistance(km).round();
    final str = rounded.toString();
    final buf = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) buf.write(',');
      buf.write(str[i]);
    }
    return '${buf.toString()} $distanceUnit';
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
    DateTime? customStartDate,
    DateTime? customEndDate,
    bool clearCustomDateRange = false,
    HomeBaseInfo? homeBaseOverride,
    bool clearHomeBaseOverride = false,
    bool? useMiles,
    bool? isCachedLocal,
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
    bool? isExporting,
    double? exportProgress,
    String? exportLabel,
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
      customStartDate: clearCustomDateRange
          ? null
          : (customStartDate ?? this.customStartDate),
      customEndDate: clearCustomDateRange
          ? null
          : (customEndDate ?? this.customEndDate),
      homeBaseOverride: clearHomeBaseOverride
          ? null
          : (homeBaseOverride ?? this.homeBaseOverride),
      useMiles: useMiles ?? this.useMiles,
      isCachedLocal: isCachedLocal ?? this.isCachedLocal,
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
      isExporting: isExporting ?? this.isExporting,
      exportProgress: exportProgress ?? this.exportProgress,
      exportLabel: exportLabel ?? this.exportLabel,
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
    customStartDate,
    customEndDate,
    homeBaseOverride,
    useMiles,
    isCachedLocal,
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
    isExporting,
    exportProgress,
    exportLabel,
  ];
}
