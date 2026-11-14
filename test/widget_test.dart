import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:snoop/core/ble_rules.dart';
import 'package:snoop/core/classify.dart';
import 'package:snoop/core/tone_mapping.dart';
import 'package:snoop/core/verdict.dart';
import 'package:snoop/main.dart';
import 'package:snoop/platform/ble.dart';
import 'package:snoop/platform/device_channel.dart';
import 'package:snoop/platform/net_channel.dart';
import 'package:snoop/platform/permissions.dart';
import 'package:snoop/scan/net_scanner.dart';
import 'package:snoop/screens/ble_screen.dart';
import 'package:snoop/screens/light_screen.dart';
import 'package:snoop/screens/network_screen.dart';
import 'package:snoop/screens/settings_screen.dart';
import 'package:snoop/services.dart';
import 'package:snoop/settings/settings_store.dart';
import 'package:theme/theme.dart';

class FakeDevice implements Device {
  @override
  Stream<FieldSample> field() => const Stream.empty();
  @override
  Future<void> keepScreenOn(bool on) async {}
  @override
  Future<void> setTone(FeedbackParams p) async {}
  @override
  Future<void> stopTone() async {}
  @override
  Future<void> vibrate(int ms) async {}
}

class FakeNet implements NetPlatform {
  FakeNet(this.info);
  final NetInfo? info;
  @override
  Future<NetInfo?> networkInfo() async => info;
  @override
  Future<void> setMulticast(bool on) async {}
  @override
  Future<double?> ping(String ip, {int timeoutMs = 400}) async => null;
  @override
  Future<List<NsdHit>> browseServices(List<String> types, {int durationMs = 5000}) async => const [];
  @override
  Future<Map<String, String>> arpTable() async => const {};
}

class FakeScan implements NetworkScan {
  FakeScan(this.result);
  final NetScanResult? result;
  int runs = 0;
  @override
  Future<NetScanResult?> run(NetInfo info, {void Function(ScanProgress)? onProgress}) async {
    runs++;
    return result;
  }

  @override
  void cancel() {}
}

class FakeBle implements BlePlatform {
  FakeBle({this.hits = const [], this.supported = true});
  final List<BleHit> hits;
  final bool supported;
  @override
  Future<bool> isSupported() async => supported;
  @override
  Future<bool> ensureOn() async => true;
  @override
  Stream<List<BleHit>> scan(Duration duration) => Stream.value(hits);
  @override
  Future<void> stop() async {}
}

class FakePerms implements Permissions {
  FakePerms({this.camState = PermState.granted, this.bleState = PermState.granted});
  PermState camState;
  PermState bleState;
  @override
  Future<PermState> camera() async => camState;
  @override
  Future<PermState> bluetoothScan() async => bleState;
  @override
  Future<void> openSettings() async {}
}

Services makeServices({
  NetInfo? info = const NetInfo(ip: '192.168.1.5', prefix: 24, gateway: '192.168.1.1'),
  NetScanResult? scanResult,
  FakeBle? ble,
  FakePerms? perms,
}) {
  final net = FakeNet(info);
  return Services(
    settings: SettingsStore.memory(),
    device: FakeDevice(),
    net: net,
    scanner: FakeScan(scanResult),
    ble: ble ?? FakeBle(),
    permissions: perms ?? FakePerms(),
  );
}

ScannedHost host(String ip, HostEvidence e) => ScannedHost(e, assessHost(e));

/// A tall phone so the whole home list is on screen.
void tallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(900, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('home shows the five checks, the guides and the settings button', (tester) async {
    tallScreen(tester);
    await tester.pumpWidget(SnoopApp(services: makeServices()));
    expect(find.text('Snoop'), findsOneWidget);
    for (final t in ['1. Network scan', '2. IR finder', '3. Lens glint finder', '4. Magnet sweep', '5. Bluetooth scan']) {
      expect(find.text(t), findsOneWidget);
    }
    expect(find.text('Not run'), findsNWidgets(5));
    expect(find.text('Where to look'), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);
    expect(find.text('Start a new check'), findsNothing);
  });

  testWidgets('a finished scan shows its verdict and the new-check button', (tester) async {
    tallScreen(tester);
    final s = makeServices();
    await tester.pumpWidget(SnoopApp(services: s));
    s.results.set(ScanKind.network, const ScanSummary(Verdict.alert, '1 likely camera on this network'));
    await tester.pump();
    expect(find.text('Found'), findsOneWidget);
    expect(find.text('1 likely camera on this network'), findsOneWidget);
    expect(find.text('Something needs a look'), findsOneWidget);
    expect(find.text('Start a new check'), findsOneWidget);
    await tester.tap(find.text('Start a new check'));
    await tester.pump();
    expect(find.text('Not run'), findsNWidgets(5));
  });

  testWidgets('the where to look guide opens', (tester) async {
    tallScreen(tester);
    await tester.pumpWidget(SnoopApp(services: makeServices()));
    await tester.tap(find.text('Where to look'));
    await tester.pumpAndSettle();
    expect(find.text('Common hiding places'), findsOneWidget);
    expect(find.text('Smoke detectors and sensors'), findsOneWidget);
  });

  testWidgets('settings lists appearance, update and developer sections', (tester) async {
    await tester.pumpWidget(UiApp(home: SettingsScreen(settings: SettingsStore.memory())));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(UiAppearanceSection), findsOneWidget);
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -3000));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(UiUpdateSection), findsOneWidget);
    expect(find.byType(UiDeveloperSection), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('network scan without Wi-Fi asks to join one', (tester) async {
    await tester.pumpWidget(UiApp(home: NetworkScreen(services: makeServices(info: null))));
    await tester.pumpAndSettle();
    expect(find.text('Join the room Wi-Fi first'), findsOneWidget);
  });

  testWidgets('network scan lists flagged devices and records the verdict', (tester) async {
    final cam = host('192.168.1.64', HostEvidence(ip: '192.168.1.64', openPorts: {554, 80}, names: {'IPC-Front'}));
    final tv = host('192.168.1.70', HostEvidence(ip: '192.168.1.70', openPorts: {8080}, names: {'Living Room TV'}));
    final me = host('192.168.1.5', HostEvidence(ip: '192.168.1.5', isSelf: true));
    const info = NetInfo(ip: '192.168.1.5', prefix: 24, gateway: '192.168.1.1');
    final s = makeServices(
      scanResult: NetScanResult(info: info, hosts: [cam, tv, me], capped: false, macsKnown: false),
    );
    await tester.pumpWidget(UiApp(home: NetworkScreen(services: s)));
    await tester.pumpAndSettle();
    expect(find.text('IPC-Front'), findsOneWidget);
    expect(find.text('Likely camera'), findsOneWidget);
    expect(find.text('This phone'), findsNothing);
    expect(find.text('No MAC addresses'), findsOneWidget);
    expect(s.results.of(ScanKind.network).verdict, Verdict.alert);
    await tester.tap(find.text('IPC-Front'));
    await tester.pumpAndSettle();
    expect(find.text('Why'), findsOneWidget);
    expect(find.textContaining('Port 554 open'), findsOneWidget);
  });

  testWidgets('IR finder explains when the camera permission is denied', (tester) async {
    final s = makeServices(perms: FakePerms(camState: PermState.denied));
    await tester.pumpWidget(UiApp(home: LightScreen(services: s, mode: LightMode.ir)));
    await tester.pumpAndSettle();
    expect(find.text('Camera access needed'), findsOneWidget);
    expect(find.text('Allow camera'), findsOneWidget);
  });

  testWidgets('glint finder reports a blocked camera permission', (tester) async {
    final s = makeServices(perms: FakePerms(camState: PermState.blockedForever));
    await tester.pumpWidget(UiApp(home: LightScreen(services: s, mode: LightMode.glint)));
    await tester.pumpAndSettle();
    expect(find.text('Camera is blocked'), findsOneWidget);
    expect(find.text('Open settings'), findsOneWidget);
  });

  testWidgets('bluetooth scan flags camera-like and unnamed devices', (tester) async {
    final ble = FakeBle(hits: const [
      BleHit(id: 'a', name: 'IPCAM_1234', rssi: -60),
      BleHit(id: 'b', name: '', rssi: -40),
      BleHit(id: 'c', name: 'Galaxy Buds', rssi: -70),
    ]);
    final s = makeServices(ble: ble);
    await tester.pumpWidget(UiApp(home: BleScreen(services: s)));
    await tester.pumpAndSettle();
    expect(find.text('Camera-like'), findsOneWidget);
    expect(find.text('No name'), findsOneWidget);
    expect(find.text('Galaxy Buds'), findsOneWidget);
    expect(s.results.of(ScanKind.bluetooth).verdict, Verdict.alert);
    expect(BleFlag.values, contains(BleFlag.cameraLike));
  });

  testWidgets('bluetooth scan handles a denied permission', (tester) async {
    final s = makeServices(perms: FakePerms(bleState: PermState.denied));
    await tester.pumpWidget(UiApp(home: BleScreen(services: s)));
    await tester.pumpAndSettle();
    expect(find.text('Bluetooth permission needed'), findsOneWidget);
    expect(s.results.of(ScanKind.bluetooth).verdict, Verdict.notRun);
  });

  testWidgets('bluetooth scan on a phone without BLE', (tester) async {
    final s = makeServices(ble: FakeBle(supported: false));
    await tester.pumpWidget(UiApp(home: BleScreen(services: s)));
    await tester.pumpAndSettle();
    expect(find.text('No Bluetooth LE'), findsOneWidget);
  });

  test('ScanResults ignores a not-run summary after a real one', () {
    final r = ScanResults()
      ..set(ScanKind.ir, const ScanSummary(Verdict.review, 'x'))
      ..set(ScanKind.ir, ScanSummary.none);
    expect(r.of(ScanKind.ir).verdict, Verdict.review);
    expect(r.doneCount, 1);
    expect(r.overall, Verdict.review);
  });
}
