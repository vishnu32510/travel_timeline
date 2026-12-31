<br/>
<p align="center">
  <a href="https://apps.apple.com/us/app/roamline-timeline-visualizer/id6852888294">
    <img src="assets/icon/app_icon.png" alt="RoamLine Logo" width="88" height="88" style="border-radius: 18px;">
  </a>
  <h1 align="center">RoamLine: Timeline Visualizer</h1>
  <p align="center">
    100% offline, privacy-first Google Maps Timeline visualizer for iOS, Android &amp; Web — animate flights, drives, and trains across an Editorial Atlas map, unlock every state and country in gold, and export Reel-ready MP4 videos on-device.
  </p>
  <p align="center">
    <a href="https://apps.apple.com/us/app/roamline-timeline-visualizer/id6852888294"><strong>Apple App Store (Live)</strong></a>
    &nbsp;·&nbsp;
    <a href="https://vishnu32510.github.io/travel_timeline/app/"><strong>Live Web Demo</strong></a>
    &nbsp;·&nbsp;
    <a href="https://vishnu32510.github.io/travel_timeline/"><strong>Support &amp; Privacy</strong></a>
    &nbsp;·&nbsp;
    <a href="https://github.com/vishnu32510/code_store"><strong>Modular Packages (code_store)</strong></a>
  </p>
</p>

## Demo & Screenshots

* **iOS App Store:** [Download RoamLine: Timeline Visualizer on the App Store](https://apps.apple.com/us/app/roamline-timeline-visualizer/id6852888294)
* **Live Web Demo:** [https://vishnu32510.github.io/travel_timeline/app/](https://vishnu32510.github.io/travel_timeline/app/) *(runs 100% client-side — try the built-in 2026 Demo Journey or drop your own `Timeline.json`)*
* **Support, FAQ & Privacy Policy:** [https://vishnu32510.github.io/travel_timeline/](https://vishnu32510.github.io/travel_timeline/)

<table>
  <tr>
    <td align="center"><img src="store_assets/app_store/iphone_63/01_year_on_map.png" alt="Your Year on the Map" width="180"/><br/><sub><b>Your Year on the Map</b></sub></td>
    <td align="center"><img src="store_assets/app_store/iphone_63/02_unlock_territories.png" alt="Unlock States & Countries" width="180"/><br/><sub><b>Unlock States &amp; Countries</b></sub></td>
    <td align="center"><img src="store_assets/app_store/iphone_63/03_travel_passport.png" alt="Interactive Travel Passport" width="180"/><br/><sub><b>Travel Passport</b></sub></td>
    <td align="center"><img src="store_assets/app_store/iphone_63/04_export_reels.png" alt="One-Tap MP4 Reel & PNG Export" width="180"/><br/><sub><b>MP4 Reel &amp; PNG Export</b></sub></td>
    <td align="center"><img src="store_assets/app_store/iphone_63/05_offline_private.png" alt="100% Offline & Private" width="180"/><br/><sub><b>100% Offline &amp; Private</b></sub></td>
  </tr>
</table>

## Features

* **100% Offline & Zero Cloud Uploads** — Zero AI, zero accounts, zero API keys; your Google Maps location history is parsed entirely on-device in a background Dart `Isolate`
* **Supports All 4 Google Maps Timeline Formats + `.zip`** — iOS on-device (`Timeline.json` / `location-history.json`), Android on-device (`semanticSegments`), Legacy Google Takeout Semantic (`timelineObjects`), and Legacy Takeout `Records.json`
* **Offline Global Territory Unlocking (`code_store_geo`)** — Bundled Natural Earth countries (176), states/provinces (4,381), world cities (5,500), and IATA airports (4,575) with spatial-grid Ray-Casting point-in-polygon matching and border-edge disambiguation
* **Editorial Atlas & Midnight Atlas Themes (`code_store_theme`)** — Deep teal chrome, warm cream focus map, golden conquered state/country fills, white-cased dashed crimson flight arcs with rotating ✈️ icons, rolling `km` / `mi` distance odometer, and smooth portrait-aware chase camera
* **Dynamic Transport Counters & Travel Passport** — Live JSON-driven counters (✈️ flights, 🚗 drives, 🏍️ rides, 🚆 trains, 🚌 buses, ⛴️ ferries, 🧳 trips), World % & US States % tracker, 1-tap border/layover exclusion, custom date range filter, and home base override
* **Native On-Device MP4 Reel & PNG Export (`code_store_video_export`)** — Hardware-accelerated H.264 MP4 export (`Fast Reel` & `Full-Length`) via iOS `AVAssetWriter` / Android `MediaCodec`, plus instant Full Map PNG summary cards and Clean Reel Mode

## Built With

* Flutter SDK + `GetIt` + BLoC (`TimelineCubit`, `ThemeBloc`)
* Modular [`code_store`](https://github.com/vishnu32510/code_store) packages consumed directly via Git:
  * `code_store_core` — Core DI, services, and `StepGuideCard`
  * `code_store_theme` — Dynamic `ThemeBloc` & `AtlasPalette`
  * `code_store_geo` — Offline spatial-grid point-in-polygon index, city & IATA airport lookup
  * `code_store_file_import` — Multi-format JSON/ZIP document picker & reader
  * `code_store_video_export` — Native iOS `AVAssetWriter` / Android `MediaCodec` H.264 MP4 encoder
  * `code_store_share` — Cross-platform image/video sharing & photo library export
* Natural Earth public-domain geographic boundaries

## Setup & Run

1. **Clone**
   ```bash
   git clone https://github.com/vishnu32510/travel_timeline.git
   cd travel_timeline
   ```

2. **Dependencies**
   ```bash
   flutter pub get
   ```

3. **Test**
   ```bash
   flutter test
   ```

4. **Run**
   ```bash
   flutter run
   ```
   *(Or run locally in Chrome: `flutter run -d chrome`)*

## Store Listing & Marketing Assets (`store_assets/`)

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
| **Marketing** | 9:16 Promo Reel (H.264 + AAC) | `1080 × 1920` | `store_assets/marketing/RoamLine_Promo_Reel.mp4` |

## Authors

* **Vishnu Priyan** - *Mobile & AI Engineer* - [vishnu32510](https://github.com/vishnu32510)
