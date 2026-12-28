import 'package:latlong2/latlong.dart';

/// Axis-aligned bounding box used to reject non-matching polygons in O(1).
class GeoBBox {
  final double minLat;
  final double maxLat;
  final double minLng;
  final double maxLng;

  const GeoBBox({
    required this.minLat,
    required this.maxLat,
    required this.minLng,
    required this.maxLng,
  });

  bool contains(double lat, double lng) {
    return lat >= minLat && lat <= maxLat && lng >= minLng && lng <= maxLng;
  }

  LatLng get center => LatLng((minLat + maxLat) / 2, (minLng + maxLng) / 2);
}

/// Offline country or state/province polygon loaded from bundled GeoJSON.
class GeoTerritory {
  final String id;
  final String name;
  final String countryName;
  final String iso2;
  final String postal;
  final bool isCountry;
  final List<List<LatLng>> rings;
  final GeoBBox bbox;

  const GeoTerritory({
    required this.id,
    required this.name,
    required this.countryName,
    required this.iso2,
    required this.postal,
    required this.isCountry,
    required this.rings,
    required this.bbox,
  });

  String get displayLabel => isCountry ? name : '$name, $countryName';
}

class OfflineCity {
  final String name;
  final String stateName;
  final String iso2;
  final double lat;
  final double lng;

  const OfflineCity({
    required this.name,
    required this.stateName,
    required this.iso2,
    required this.lat,
    required this.lng,
  });
}

class OfflineAirport {
  final String iata;
  final String city;
  final String iso2;
  final double lat;
  final double lng;

  const OfflineAirport({
    required this.iata,
    required this.city,
    required this.iso2,
    required this.lat,
    required this.lng,
  });
}

class TerritoryUnlockEvent {
  final String territoryId;
  final String name;
  final String countryName;
  final String iso2;
  final bool isCountry;
  final DateTime unlockedAt;
  final int tripIndex;

  const TerritoryUnlockEvent({
    required this.territoryId,
    required this.name,
    required this.countryName,
    required this.iso2,
    required this.isCountry,
    required this.unlockedAt,
    required this.tripIndex,
  });

  String get flagEmoji {
    final code = iso2.toUpperCase();
    if (code.length != 2) return '🌍';
    final a = code.codeUnitAt(0);
    final b = code.codeUnitAt(1);
    if (a < 65 || a > 90 || b < 65 || b > 90) return '🌍';
    return String.fromCharCodes([0x1F1E6 + (a - 65), 0x1F1E6 + (b - 65)]);
  }

  Map<String, dynamic> toJson() => {
    'id': territoryId,
    'n': name,
    'cn': countryName,
    'c': iso2,
    'ic': isCountry,
    'at': unlockedAt.millisecondsSinceEpoch,
    'ti': tripIndex,
  };

  factory TerritoryUnlockEvent.fromJson(Map<String, dynamic> j) =>
      TerritoryUnlockEvent(
        territoryId: j['id'] as String,
        name: j['n'] as String,
        countryName: j['cn'] as String,
        iso2: j['c'] as String,
        isCountry: j['ic'] as bool,
        unlockedAt: DateTime.fromMillisecondsSinceEpoch(
          j['at'] as int,
          isUtc: true,
        ),
        tripIndex: j['ti'] as int,
      );
}
