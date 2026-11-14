import 'package:permission_handler/permission_handler.dart';

enum PermState { granted, denied, blockedForever }

/// Runtime permissions the scans need. Abstract so screens can be tested.
abstract class Permissions {
  Future<PermState> camera();
  Future<PermState> bluetoothScan();

  /// Opens the system settings page of this app.
  Future<void> openSettings();
}

class SystemPermissions implements Permissions {
  const SystemPermissions();

  PermState _map(PermissionStatus s) {
    if (s.isGranted || s.isLimited) return PermState.granted;
    if (s.isPermanentlyDenied) return PermState.blockedForever;
    return PermState.denied;
  }

  @override
  Future<PermState> camera() async => _map(await Permission.camera.request());

  @override
  Future<PermState> bluetoothScan() async {
    // Android 11 and older need location for Bluetooth scanning; the manifest
    // only declares it up to API 30, so the request is a no-op on newer phones.
    await Permission.locationWhenInUse.request();
    return _map(await Permission.bluetoothScan.request());
  }

  @override
  Future<void> openSettings() async {
    await openAppSettings();
  }
}
