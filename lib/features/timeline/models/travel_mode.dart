import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Normalized transport mode parsed from Google Maps Timeline JSON.
enum TravelMode {
  flight,
  drive,
  motorcycle,
  train,
  bus,
  ferry,
  cycle,
  walk,
  other;

  /// Parses raw iOS/Android/Takeout activity strings into a [TravelMode].
  static TravelMode fromRaw(String? raw) {
    if (raw == null || raw.trim().isEmpty) return TravelMode.other;
    final v = raw.trim().toLowerCase().replaceAll('_', ' ');
    if (v.contains('fly') || v.contains('air') || v.contains('plane')) {
      return TravelMode.flight;
    }
    if (v.contains('motorcycl') || v.contains('scooter')) {
      return TravelMode.motorcycle;
    }
    if (v.contains('passenger vehicle') ||
        v.contains('driving') ||
        v.contains('car') ||
        v.contains('taxi') ||
        v.contains('vehicle')) {
      return TravelMode.drive;
    }
    if (v.contains('train') ||
        v.contains('subway') ||
        v.contains('rail') ||
        v.contains('tram')) {
      return TravelMode.train;
    }
    if (v.contains('bus') || v.contains('coach')) {
      return TravelMode.bus;
    }
    if (v.contains('ferry') || v.contains('boat') || v.contains('sail')) {
      return TravelMode.ferry;
    }
    if (v.contains('cycl') || v.contains('bik')) {
      return TravelMode.cycle;
    }
    if (v.contains('walk') || v.contains('run') || v.contains('hik')) {
      return TravelMode.walk;
    }
    return TravelMode.other;
  }

  String pluralLabel(int count) {
    return switch (this) {
      TravelMode.flight => count == 1 ? 'flight' : 'flights',
      TravelMode.drive => count == 1 ? 'drive' : 'drives',
      TravelMode.motorcycle => count == 1 ? 'ride' : 'rides',
      TravelMode.train => count == 1 ? 'train' : 'trains',
      TravelMode.bus => count == 1 ? 'bus' : 'buses',
      TravelMode.ferry => count == 1 ? 'ferry' : 'ferries',
      TravelMode.cycle => count == 1 ? 'cycle' : 'cycles',
      TravelMode.walk => count == 1 ? 'walk' : 'walks',
      TravelMode.other => count == 1 ? 'leg' : 'legs',
    };
  }

  IconData get icon {
    return switch (this) {
      TravelMode.flight => Icons.flight_rounded,
      TravelMode.drive => Icons.directions_car_rounded,
      TravelMode.motorcycle => Icons.two_wheeler_rounded,
      TravelMode.train => Icons.train_rounded,
      TravelMode.bus => Icons.directions_bus_rounded,
      TravelMode.ferry => Icons.directions_boat_rounded,
      TravelMode.cycle => Icons.pedal_bike_rounded,
      TravelMode.walk => Icons.directions_walk_rounded,
      TravelMode.other => Icons.route_rounded,
    };
  }

  Color colorFor(AtlasPalette palette) {
    return switch (this) {
      TravelMode.flight => palette.coralFlight,
      TravelMode.drive => palette.carTint,
      TravelMode.motorcycle => palette.motorcycleTint,
      TravelMode.train => palette.trainTint,
      TravelMode.bus => palette.busTint,
      TravelMode.ferry => palette.ferryTint,
      TravelMode.cycle => palette.trainTint,
      TravelMode.walk => palette.chromeTextSecondary,
      TravelMode.other => palette.chromeTextSecondary,
    };
  }

  /// Priority order when displaying dynamic mode counters in the footer.
  int get displayPriority {
    return switch (this) {
      TravelMode.flight => 0,
      TravelMode.drive => 1,
      TravelMode.motorcycle => 2,
      TravelMode.train => 3,
      TravelMode.bus => 4,
      TravelMode.ferry => 5,
      TravelMode.cycle => 6,
      TravelMode.walk => 7,
      TravelMode.other => 8,
    };
  }
}
