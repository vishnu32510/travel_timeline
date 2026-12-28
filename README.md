![RoamLine: Travel Timeline Visualizer](assets/images/cover_banner.png)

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

## Store Listing Assets Ready for Upload (`store_assets/`)

| Platform | Asset | Exact Resolution | Path |
| :--- | :--- | :--- | :--- |
| **Apple App Store** | App Icon (RGB, no alpha) | `1024 × 1024` | `store_assets/app_store/icon_1024x1024.png` |
| **Apple App Store** | Product Page Header | `3840 × 1646` | `store_assets/app_store/header_3840x1646.png` |
| **Apple App Store** | iPhone 6.1"/6.3" Screenshots (×5) | `1206 × 2622` | `store_assets/app_store/iphone_63/` |
| **Apple App Store** | iPhone 6.9" Screenshots (×5) | `1320 × 2868` | `store_assets/app_store/iphone_69/` |
| **Apple App Store** | iPhone 6.5" Screenshots (×5) | `1284 × 2778` | `store_assets/app_store/iphone_65/` |
| **Apple App Store** | iPad 13" Screenshots (×5) | `2064 × 2752` | `store_assets/app_store/ipad_13/` |
| **Google Play Store** | Hi-Res App Icon | `512 × 512` | `store_assets/play_store/icon_512x512.png` |
| **Google Play Store** | Feature Graphic / Cover | `1024 × 500` | `store_assets/play_store/feature_graphic_1024x500.png` |
| **Google Play Store** | Phone Screenshots (×5) | `1080 × 1920` | `store_assets/play_store/phone/` |
| **Google Play Store** | 7" & 10" Tablet Screenshots (×5) | `1200 × 1920` | `store_assets/play_store/tablet/` |

## Running Locally

```bash
flutter pub get
flutter test
flutter run
```
