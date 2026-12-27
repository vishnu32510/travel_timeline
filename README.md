# RoamLine: Timeline Visualizer

A **100% offline, privacy-first Flutter app** that turns your Google Maps Timeline JSON export into a Reel-ready **Editorial Atlas** travel replay—drawing curved flight arcs & ground trails while dynamically unlocking every state and country you've conquered.

## Features
- **Zero AI, Zero API Keys, 100% On-Device**: Location history never leaves your device.
- **Supports All 4 Google Maps Timeline Formats + `.zip`**:
  - iOS on-device (`Timeline.json` / `location-history.json` root array)
  - Android on-device (`Timeline.json` with `semanticSegments`)
  - Legacy Google Takeout Semantic Location History (`timelineObjects`)
  - Legacy Google Takeout `Records.json` (`latitudeE7` / `longitudeE7`)
- **Offline Global Territory Unlocking**: Bundled Natural Earth countries (176) + global states/provinces (4,381) + major world cities (5,500) & IATA airports (4,575) matched via spatial-grid Ray-Casting point-in-polygon in a background Dart `Isolate`.
- **Editorial Atlas Aesthetic**: Deep teal chrome, warm cream focus map, golden conquered state/country fills, white-cased dashed crimson flight arcs with rotating ✈️ icon, rolling golden distance odometer, and **Midnight Atlas** dark theme switcher.
- **Dynamic JSON-Driven Transport Counters**: Automatically surfaces the transport icons & live counts present in your timeline (✈️ flights, 🚗 drives, 🏍️ rides, 🚆 trains, 🚌 buses, ⛴️ ferries, 🧳 trips) plus a tap-to-jump segmented trip bar and **Clean Reel Mode**.

## Running Locally

```bash
flutter pub get
flutter test
flutter run
```
