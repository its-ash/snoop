# Snoop (package: snoop / com.itsash.snoop)

Hidden camera detector for Android. The home screen is a guided checklist of five
scans, each with a verdict (`notRun`, `clear`, `review`, `alert`) kept in memory in
`ScanResults` (never persisted, so one room's result never leaks into the next).
Wording must stay honest: it helps you look, it cannot prove a room is clear.

1. **Network scan**: ping + TCP probe of camera ports, RTSP `OPTIONS` and HTTP
   banners, mDNS (NsdManager), SSDP/UPnP, ONVIF WS-Discovery (multicast 3702),
   ARP/MAC when Android allows (usually not on Android 10+). Rules in `core/classify.dart`.
2. **IR finder** and 3. **Lens glint finder**: one `LightScreen` with `LightMode`.
   `camera` plugin, YUV420 image stream, Y plane into `core/spots.dart`, rings drawn by
   `SpotOverlay`. Glint turns the torch on.
4. **Magnet sweep**: Metal's `DetectorEngine`, tone and vibration (copied from `../metal`).
5. **Bluetooth scan**: `flutter_blue_plus`, rules in `core/ble_rules.dart`.

Plus `GuideScreen` (where to look), `HelpScreen`, `SettingsScreen`.

## Code layout

- `lib/core/`: pure Dart, unit tested (`test/`). Add a test for every change.
  - `camera_ports.dart` (ports, weights), `oui.dart` (small bundled OUI list,
    `lookupVendor`, random-MAC check), `onvif.dart`, `ssdp.dart`, `subnet.dart`,
    `pool.dart` (the last three copied from `../netlook`), `classify.dart`
    (`assessHost`, `summarizeNetwork`, camera/benign word regexes), `ble_rules.dart`,
    `spots.dart` (`findSpots` on a luminance buffer with row stride, `SpotTracker`,
    `mapToPreview` for sensor rotation and front mirroring, `summarizeLight`),
    `field_math.dart` + `tone_mapping.dart` (from `../metal`), `verdict.dart`.
- `lib/platform/`: `net_channel.dart` (`NetPlatform`), `device_channel.dart` (`Device`,
  magnetometer, tone, vibration, keep-screen-on), `ble.dart` (`BlePlatform`),
  `permissions.dart` (`Permissions`). All abstract so tests use fakes.
- `lib/scan/net_scanner.dart`: `NetScanner implements NetworkScan`.
- `lib/services.dart`: `Services` (the seams) and `ScanResults`.
- `android/app/src/main/kotlin/com/itsash/snoop/`: `MainActivity.kt` (channels
  `com.itsash.snoop/device`, `/field`, `/net`), `MagnetStreamHandler.kt`, `ToneGenerator.kt`,
  `NetInfoReader.kt`, `NsdBrowser.kt`.

## Commands

- `make run`, `make build` (release APK), `make test` (`flutter analyze` + `flutter test`),
  `make clean`.
- Icon: SVG sources in `assets/icon/` (`logo`, `logo_foreground`, `logo_background`; a
  pixel eye with a lens highlight, white on fuchsia) -> `rsvg-convert -w 1024 -h 1024`
  to `*-1024.png`, then `dart run flutter_launcher_icons`.

## Conventions

- minSdk 26, portrait only (the spot overlay maps sensor orientation assuming portrait).
  UI only from the shared `theme` package (`../theme`, read `../theme/COMPONENTS.md`); no
  hardcoded colors. Starts in light mode. The color matrices in `light_screen.dart` only
  reshape the camera picture.
- Permissions: `INTERNET` (update check and local scan), `ACCESS_NETWORK_STATE`,
  `ACCESS_WIFI_STATE`, `CHANGE_WIFI_MULTICAST_STATE`, `CAMERA`, `VIBRATE`,
  `BLUETOOTH_SCAN` (neverForLocation), `BLUETOOTH`/`BLUETOOTH_ADMIN`/`ACCESS_FINE_LOCATION`
  (API 30 and below only). No analytics; camera frames are never stored or sent.
- Camera, flash, Bluetooth LE and the magnetometer are optional `uses-feature`.
- The network scan only talks to addresses inside the phone's own subnet.

## Release (Ash Store)

- `store.json` (id `snoop`, repo its-ash/snoop), `store.mk`, `index.html` +
  `CNAME` (`snoop.itsash.in`). See `../ash-store/store-kit/STORE.md`.
- `make deploy` = bump version -> build -> commit, tag `vX.Y.Z`, push -> GitHub
  release with `snoop.apk` -> topics, homepage, Pages. Never create releases,
  tags or asset names by hand.
- Do not edit `store.mk` here. Edit `../ash-store/store-kit/store.mk`, then run
  `make store-sync` at the workspace root.
