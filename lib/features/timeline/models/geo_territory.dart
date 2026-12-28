export 'package:code_store_geo/code_store_geo.dart'
    show GeoBBox, GeoTerritory, OfflineAirport, OfflineCity;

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
