import 'package:flutter/services.dart';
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

  static const _device = MethodChannel('com.itsash.snoop/device');

  PermState _map(PermissionStatus s) {
    if (s.isGranted || s.isLimited) return PermState.granted;
    if (s.isPermanentlyDenied) return PermState.blockedForever;
    return PermState.denied;
  }

  Future<int?> _sdkInt() async {
    try {
      return await _device.invokeMethod<int>('sdkInt');
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<PermState> camera() async => _map(await Permission.camera.request());

  @override
  Future<PermState> bluetoothScan() async {
    // Android 8 to 11 need location for Bluetooth scanning; Android 12+ needs BLUETOOTH_SCAN.
    final sdk = await _sdkInt();
    if (sdk != null && sdk <= 30) {
      return _map(await Permission.locationWhenInUse.request());
    }
    return _map(await Permission.bluetoothScan.request());
  }

  @override
  Future<void> openSettings() async {
    await openAppSettings();
  }
}
