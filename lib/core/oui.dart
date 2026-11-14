/// A small bundled list of MAC prefixes (OUIs) of camera makers and of the
/// generic IoT chip makers that cheap cameras are built on. It is a subset
/// of the IEEE registry, so a miss means nothing.
library;

enum OuiKind {
  /// The maker mostly builds cameras and recorders.
  camera,

  /// Maker of IoT modules / platforms that many cheap cameras use.
  iot,
}

class OuiVendor {
  const OuiVendor(this.name, this.kind);

  final String name;
  final OuiKind kind;
}

/// 6 hex digits, upper case, no separators -> vendor.
const Map<String, OuiVendor> _ouis = {
  // Hikvision (and Ezviz, its consumer brand, shares these)
  '4CBD8F': OuiVendor('Hikvision', OuiKind.camera),
  '2857BE': OuiVendor('Hikvision', OuiKind.camera),
  '4419B6': OuiVendor('Hikvision', OuiKind.camera),
  'BCAD28': OuiVendor('Hikvision', OuiKind.camera),
  'C056E3': OuiVendor('Hikvision', OuiKind.camera),
  '54C415': OuiVendor('Hikvision', OuiKind.camera),
  'A41437': OuiVendor('Hikvision', OuiKind.camera),
  '1868CB': OuiVendor('Hikvision', OuiKind.camera),
  '8CE748': OuiVendor('Hikvision', OuiKind.camera),
  // Dahua (and Amcrest, Lorex, Imou)
  '9C8ECD': OuiVendor('Dahua / Amcrest', OuiKind.camera),
  '3CEF8C': OuiVendor('Dahua', OuiKind.camera),
  '4C11BF': OuiVendor('Dahua', OuiKind.camera),
  '14A78B': OuiVendor('Dahua', OuiKind.camera),
  '38AF29': OuiVendor('Dahua', OuiKind.camera),
  '9002A9': OuiVendor('Dahua', OuiKind.camera),
  'E0508B': OuiVendor('Dahua', OuiKind.camera),
  'A0BD1D': OuiVendor('Dahua', OuiKind.camera),
  'BC325F': OuiVendor('Dahua', OuiKind.camera),
  '08EDED': OuiVendor('Dahua', OuiKind.camera),
  // Reolink
  'EC71DB': OuiVendor('Reolink', OuiKind.camera),
  // Wyze
  '2CAA8E': OuiVendor('Wyze', OuiKind.camera),
  'D03F27': OuiVendor('Wyze', OuiKind.camera),
  '7C78B2': OuiVendor('Wyze', OuiKind.camera),
  '80482C': OuiVendor('Wyze', OuiKind.camera),
  // Axis
  '00408C': OuiVendor('Axis', OuiKind.camera),
  'ACCC8E': OuiVendor('Axis', OuiKind.camera),
  'B8A44F': OuiVendor('Axis', OuiKind.camera),
  // Vivotek
  '0002D1': OuiVendor('Vivotek', OuiKind.camera),
  // Xiaomi / Imilab / Mijia camera platform
  '640980': OuiVendor('Xiaomi', OuiKind.iot),
  '7811DC': OuiVendor('Xiaomi', OuiKind.iot),
  '34CE00': OuiVendor('Xiaomi', OuiKind.iot),
  '286C07': OuiVendor('Xiaomi', OuiKind.iot),
  '50EC50': OuiVendor('Xiaomi', OuiKind.iot),
  'F8A45F': OuiVendor('Xiaomi', OuiKind.iot),
  '7C49EB': OuiVendor('Xiaomi', OuiKind.iot),
  '04CF8C': OuiVendor('Xiaomi', OuiKind.iot),
  // Tuya (Smart Life camera platform)
  '10D561': OuiVendor('Tuya', OuiKind.iot),
  '68572D': OuiVendor('Tuya', OuiKind.iot),
  'D81F12': OuiVendor('Tuya', OuiKind.iot),
  '84E342': OuiVendor('Tuya', OuiKind.iot),
  '7CF666': OuiVendor('Tuya', OuiKind.iot),
  // Espressif (ESP32-CAM and many hobby / cheap cameras)
  '246F28': OuiVendor('Espressif', OuiKind.iot),
  '30AEA4': OuiVendor('Espressif', OuiKind.iot),
  '240AC4': OuiVendor('Espressif', OuiKind.iot),
  '3C71BF': OuiVendor('Espressif', OuiKind.iot),
  '84CCA8': OuiVendor('Espressif', OuiKind.iot),
  '7C9EBD': OuiVendor('Espressif', OuiKind.iot),
  'A4CF12': OuiVendor('Espressif', OuiKind.iot),
  '10521C': OuiVendor('Espressif', OuiKind.iot),
  'B4E62D': OuiVendor('Espressif', OuiKind.iot),
  '8CAAB5': OuiVendor('Espressif', OuiKind.iot),
  'C82B96': OuiVendor('Espressif', OuiKind.iot),
  'ECFABC': OuiVendor('Espressif', OuiKind.iot),
  '5CCF7F': OuiVendor('Espressif', OuiKind.iot),
  '600194': OuiVendor('Espressif', OuiKind.iot),
  '18FE34': OuiVendor('Espressif', OuiKind.iot),
  'AC67B2': OuiVendor('Espressif', OuiKind.iot),
};

/// Normalises `aa:bb:cc:dd:ee:ff`, `AA-BB-CC...` or `aabbccddeeff` to 12 upper
/// case hex digits, or null when it is not a MAC address.
String? normalizeMac(String mac) {
  final hex = mac.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '').toUpperCase();
  if (hex.length != 12) return null;
  return hex;
}

/// True when the MAC is "locally administered" (bit 1 of the first byte), as
/// phones with private Wi-Fi addresses use. Such a MAC has no real vendor.
bool isRandomMac(String mac) {
  final hex = normalizeMac(mac);
  if (hex == null) return false;
  return (int.parse(hex.substring(0, 2), radix: 16) & 0x02) != 0;
}

/// Vendor for the MAC's OUI, or null when unknown or randomised.
OuiVendor? lookupVendor(String mac) {
  final hex = normalizeMac(mac);
  if (hex == null || isRandomMac(mac)) return null;
  return _ouis[hex.substring(0, 6)];
}

/// How many prefixes are bundled (for the Help screen and tests).
int get ouiCount => _ouis.length;

/// Keys must be 6 upper case hex digits; used by tests.
Iterable<String> get ouiKeys => _ouis.keys;
