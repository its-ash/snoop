# Snoop

Hidden camera detector: a guided check of hotel rooms, rentals and changing rooms.

**[Website](https://snoop.itsash.in)** · **[Download APK](https://github.com/its-ash/snoop/releases/latest/download/snoop.apk)** · Get it in **[Ash Store](https://store.itsash.in)**

## Features

- **Guided checklist**: five scans on the home screen, each with its own verdict (nothing found, check, found) and a summary for the whole room.
- **Network scan**: sweeps the room Wi-Fi with ping and port probes (RTSP 554 and 8554, web 80, 8080 and 8000, Dahua 37777, XMEye 34567, ONVIF 8899, RTMP 1935), RTSP and web banners, mDNS, SSDP/UPnP and an ONVIF WS-Discovery probe. Each device is rated Likely camera, Possible or Unlikely, with the reasons. A small built-in list of camera maker MAC prefixes is used where Android allows reading MACs.
- **IR finder**: live camera view that rings small glowing dots, the infrared LEDs of night-vision cameras. Back and front camera, with a boost view.
- **Lens glint finder**: torch on and a red view that rings tiny sharp reflections, the way a camera lens bounces light back.
- **Magnet sweep**: magnetometer deviation meter with tone and vibration, to find electronics behind mirrors, smoke detectors, clocks and chargers.
- **Bluetooth scan**: lists nearby Bluetooth LE devices and flags unnamed and camera-like ones.
- **Where to look**: a guide to the usual hiding places and the two-way mirror test.
- **Honest about limits**: it helps you look, it cannot guarantee a room is clear.
- **Private**: camera frames are never saved or sent. No accounts, no ads. The only internet use is the update check in Settings.

## Install

- **Ash Store**: install [Ash Store](https://store.itsash.in) once, then install and update Snoop from it.
- **APK**: download the [latest APK](https://github.com/its-ash/snoop/releases/latest/download/snoop.apk) on your phone and open it. Allow your browser to install unknown apps if Android asks.

Requires Android 8.0 (API 26). The IR and glint finders need a camera, the magnet sweep a magnetometer, the Bluetooth scan Bluetooth LE.

## Develop

Needs Flutter ≥ 3.44 and the shared theme package at `../theme`.

```bash
make run      # run on a connected device
make build    # release APK
make test     # flutter analyze + flutter test
make deploy   # bump version, build, tag, push, GitHub release (see store.mk)
```

## Release

`make deploy` follows the Ash Store kit (`store.mk`, `store.json`): it bumps the
version in `pubspec.yaml`, builds, commits, tags `vX.Y.Z`, pushes, and publishes
a GitHub release with `snoop.apk`. Ash Store and the website pick up the new
version from that release.

## Project layout

```
lib/
├── main.dart                    # UiApp + HomeScreen
├── services.dart                # Services (platform seams), ScanResults (verdict per scan)
├── core/                        # pure, tested logic
│   ├── camera_ports.dart        # camera port list and weights
│   ├── oui.dart                 # bundled camera-maker MAC prefixes
│   ├── onvif.dart               # WS-Discovery probe and parser
│   ├── ssdp.dart, subnet.dart, pool.dart   # from netlook
│   ├── classify.dart            # Likely / Possible / Unlikely rules, network verdict
│   ├── ble_rules.dart           # Bluetooth flags and verdict
│   ├── spots.dart               # bright-spot finder on luminance, tracker, preview mapping
│   ├── field_math.dart, tone_mapping.dart  # magnetometer engine and feedback (from metal)
│   └── verdict.dart
├── platform/                    # channels and plugins: net, device, ble, permissions
├── scan/net_scanner.dart        # the network scan
├── settings/settings_store.dart
├── widgets/                     # deviation meter, spot overlay, verdict pill
└── screens/                     # home, network, light (IR + glint), magnet, ble, guide, help, settings
android/app/src/main/kotlin/com/itsash/snoop/
├── MainActivity.kt              # channels: device, field, net
├── MagnetStreamHandler.kt       # uncalibrated magnetometer at 100 Hz
├── ToneGenerator.kt             # AudioTrack sine tone
├── NetInfoReader.kt             # IP, prefix, gateway
└── NsdBrowser.kt                # mDNS / DNS-SD
```

## License

No license file is included yet.

Built by [itsash.in](https://itsash.in).
