// U5 — Settings → Network page: loads the camera's uplink config over BLE,
// edits it, and applies it back.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sst_cam_app/core/state/persisted_match_store.dart';
import 'package:sst_cam_app/core/ble/ble_providers.dart';
import 'package:sst_cam_app/core/ble/ble_service.dart'
    show BleNetworkConfigUnsupportedException;
import 'package:sst_cam_app/core/models/command.dart' show DeviceInfoResponse;
import 'package:sst_cam_app/core/models/network_config.dart';
import 'package:sst_cam_app/core/wifi/wifi_handoff.dart'
    show PreviewReachabilityProbe, previewProbeProvider;
import 'package:sst_cam_app/features/camera/camera_state.dart'
    show activeCameraIdProvider;
import 'package:sst_cam_app/core/wifi/wifi_providers.dart'
    show wifiServiceProvider;
import 'package:sst_cam_app/features/discovery/discovery_page.dart';
import 'package:sst_cam_app/features/settings/network/network_settings_page.dart';
import 'package:sst_cam_app/mock/emulator/mock_ble_service.dart';
import 'package:sst_cam_app/mock/emulator/mock_wifi_service.dart';

MockBleService _newMock() => MockBleService(
  scanDeviceAppearDelays: const [Duration.zero],
  connectionDelay: Duration.zero,
  randomSeed: 1,
);

/// A MockBleService whose network-config round-trips are scripted by the test:
/// a fixed get result, a settable set behaviour, and a call counter — lets the
/// widget tests drive the error / unsupported / live-state / double-tap paths
/// without touching the rest of the BLE surface.
class _ScriptedBleService extends MockBleService {
  _ScriptedBleService({this.getResult, this.getThrows, this.setThrows})
    : super(
        scanDeviceAppearDelays: const [Duration.zero],
        connectionDelay: Duration.zero,
        randomSeed: 1,
      );

  final NetworkConfigResult? getResult;
  final Object? getThrows;
  final Object? setThrows;

  int setCalls = 0;
  NetworkConfig? lastSet;

  @override
  Future<NetworkConfigResult> getNetworkConfig(String deviceId) async {
    await Future<void>.delayed(const Duration(milliseconds: 10));
    if (getThrows != null) throw getThrows!;
    return getResult ?? _empty();
  }

  @override
  Future<NetworkConfigResult> setNetworkConfig(
    String deviceId,
    NetworkConfig config,
  ) async {
    setCalls++;
    lastSet = config;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    if (setThrows != null) throw setThrows!;
    return NetworkConfigResult(
      config: config,
      ethernetUp: config.ethernet.enabled,
      ethernetAddress: config.ethernet.enabled ? '10.0.0.5/24' : '',
      wifiUp: false,
      wifiStatus: '',
    );
  }

  static NetworkConfigResult _empty() => const NetworkConfigResult(
    config: NetworkConfig(),
    ethernetUp: false,
    ethernetAddress: '',
    wifiUp: false,
    wifiStatus: '',
  );
}

class _SwitchingBleService extends MockBleService {
  _SwitchingBleService()
    : super(
        scanDeviceAppearDelays: const [Duration.zero],
        connectionDelay: Duration.zero,
      );

  int aReads = 0;
  bool failB = true;

  @override
  Future<NetworkConfigResult> getNetworkConfig(String deviceId) async {
    await Future<void>.delayed(const Duration(milliseconds: 10));
    if (deviceId == 'camera-b') {
      if (failB) throw Exception('B read failed');
      return const NetworkConfigResult(
        config: NetworkConfig(),
        ethernetUp: false,
        ethernetAddress: '',
        wifiUp: false,
        wifiStatus: '',
      );
    }
    final first = aReads++ == 0;
    return NetworkConfigResult(
      config: const NetworkConfig(
        ethernet: EthernetUplink(
          enabled: true,
          ip: UplinkIp(dhcp: false, address: '10.0.0.9/24'),
        ),
      ),
      ethernetUp: first,
      ethernetAddress: first ? '10.0.0.9/24' : '',
      wifiUp: false,
      wifiStatus: '',
      lanPath: first ? LanPath.ethernet : LanPath.none,
    );
  }
}

class _DeferredCameraBle extends MockBleService {
  _DeferredCameraBle() : super(connectionDelay: Duration.zero);

  final setA = Completer<NetworkConfigResult>();
  final bondA = Completer<void>();
  final confirmA = Completer<ConfirmLanPathResult>();
  final confirmedWifiA = Completer<ConfirmPreviewReachableResult>();
  bool deferBond = false;
  bool deferSet = false;
  bool deferConfirm = false;
  bool deferWifiConfirm = false;
  bool ethernetHandshake = false;
  bool connectedWifi = false;
  bool bConnectedWifi = false;
  final setDevices = <String>[];
  final ethernetConfirms = <String>[];
  final wifiConfirms = <String>[];

  @override
  Future<NetworkConfigResult> getNetworkConfig(String deviceId) async =>
      deviceId == 'camera-b'
      ? NetworkConfigResult(
          config: NetworkConfig(
            ethernet: const EthernetUplink(
              enabled: true,
              ip: UplinkIp(dhcp: false, address: '10.0.0.22/24'),
            ),
            wifi: WifiUplink(enabled: bConnectedWifi, ssid: 'B-Net'),
          ),
          ethernetUp: true,
          ethernetAddress: '10.0.0.22/24',
          wifiUp: bConnectedWifi,
          wifiStatus: '',
          inSharedWifi: bConnectedWifi,
          currentSsid: bConnectedWifi ? 'B-Net' : '',
        )
      : NetworkConfigResult(
          config: NetworkConfig(
            ethernet: const EthernetUplink(
              enabled: true,
              ip: UplinkIp(dhcp: false, address: '10.0.0.11/24'),
            ),
            wifi: WifiUplink(enabled: connectedWifi, ssid: 'Old-Net'),
          ),
          ethernetUp: true,
          ethernetAddress: '10.0.0.11/24',
          wifiUp: connectedWifi,
          wifiStatus: '',
          inSharedWifi: connectedWifi,
          currentSsid: connectedWifi ? 'Old-Net' : '',
          lanPath: ethernetHandshake ? LanPath.ethernet : LanPath.none,
          ethernetEndpoint: ethernetHandshake ? '10.0.0.11' : '',
          ethernetCredential: ethernetHandshake ? 'preview:secret' : '',
          ethernetConfirmId: ethernetHandshake ? 7 : 0,
        );

  @override
  Future<void> ensureBonded(String deviceId) =>
      deferBond && deviceId == 'camera-a' ? bondA.future : Future.value();

  @override
  Future<NetworkConfigResult> setNetworkConfig(
    String deviceId,
    NetworkConfig config,
  ) {
    setDevices.add(deviceId);
    return deferSet && deviceId == 'camera-a'
        ? setA.future
        : Future.value(
            NetworkConfigResult(
              config: config,
              ethernetUp: false,
              ethernetAddress: '',
              wifiUp: false,
              wifiStatus: '',
              migrationId: config.wifi.enabled ? 3 : 0,
              previewEndpoint: config.wifi.enabled ? '10.0.0.11' : '',
              previewCredential: config.wifi.enabled ? 'preview:secret' : '',
            ),
          );
  }

  @override
  Future<ConfirmLanPathResult> confirmLanPath(
    String deviceId, {
    required int confirmId,
    required LanPath path,
    required bool reachable,
  }) {
    ethernetConfirms.add(deviceId);
    return deferConfirm && deviceId == 'camera-a'
        ? confirmA.future
        : Future.value(
            ConfirmLanPathResult(
              confirmId: confirmId,
              committedPath: path,
              committed: reachable,
            ),
          );
  }

  @override
  Future<ConfirmPreviewReachableResult> confirmPreviewReachable(
    String deviceId, {
    required int migrationId,
    required bool reachable,
  }) {
    wifiConfirms.add(deviceId);
    return deferWifiConfirm && deviceId == 'camera-a'
        ? confirmedWifiA.future
        : Future.value(
            ConfirmPreviewReachableResult(
              migrationId: migrationId,
              inSharedWifi: reachable,
            ),
          );
  }
}

class _ImmediateProbe implements PreviewReachabilityProbe {
  @override
  Future<bool> probe(String endpoint, String credential) async => true;
}

class _DeferredProbe implements PreviewReachabilityProbe {
  final response = Completer<bool>();
  @override
  Future<bool> probe(String endpoint, String credential) => response.future;
}

Future<(ProviderContainer, _DeferredCameraBle)> _pumpTwoCameras(
  WidgetTester tester,
  _DeferredCameraBle ble, {
  PreviewReachabilityProbe? probe,
}) async {
  final container = ProviderContainer(
    overrides: [
      bleServiceProvider.overrideWithValue(ble),
      wifiServiceProvider.overrideWithValue(
        MockWifiService(mockPhoneSsid: 'New-Net'),
      ),
      connectedDeviceInfoProvider('camera-a').overrideWith(
        (_) async =>
            const DeviceInfoResponse(deviceId: 'camera-a', protocolVersion: 5),
      ),
      connectedDeviceInfoProvider('camera-b').overrideWith(
        (_) async =>
            const DeviceInfoResponse(deviceId: 'camera-b', protocolVersion: 5),
      ),
      if (probe != null) previewProbeProvider.overrideWithValue(probe),
    ],
  );
  addTearDown(container.dispose);
  addTearDown(ble.dispose);
  container.read(activeCameraIdProvider.notifier).state = 'camera-a';
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: NetworkSettingsPage()),
    ),
  );
  await tester.pump();
  await tester.pump();
  if (!ble.ethernetHandshake) await tester.pumpAndSettle();
  return (container, ble);
}

Future<void> _switchToB(
  WidgetTester tester,
  ProviderContainer container,
) async {
  container.read(activeCameraIdProvider.notifier).state = 'camera-b';
  await tester.pumpAndSettle();
  expect(find.text('10.0.0.22/24'), findsWidgets);
}

Future<void> _pump(WidgetTester tester, MockBleService mock) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        bleServiceProvider.overrideWithValue(mock),
        // The page reads the phone's own SSID for provisioning; override the
        // WiFi service so it never touches the (unhandled) platform channel.
        wifiServiceProvider.overrideWithValue(
          MockWifiService(mockPhoneSsid: null),
        ),
        activeCameraIdProvider.overrideWith((ref) => 'sst-cam-0001'),
      ],
      child: const MaterialApp(home: NetworkSettingsPage()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'Advanced editor is Ethernet-only (WiFi is the provisioning card)',
    (tester) async {
      final mock = _newMock();
      await _pump(tester, mock);

      // The legacy Advanced uplink editor manages Ethernet only. The WiFi uplink is
      // provisioned exclusively via the phone's-SSID card (INV1) — there is no
      // free-form "type any SSID" editor.
      expect(find.text('Ethernet'), findsOneWidget);
      expect(find.text('Apply'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'SSID'), findsNothing);

      await mock.dispose();
    },
  );

  testWidgets('enabling ethernet reveals it and Apply pushes the config', (
    tester,
  ) async {
    final mock = _newMock();
    await _pump(tester, mock);

    // Toggle the first Switch (the Ethernet section's enable).
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Apply'));
    // pump past the mock's apply delay (don't pumpAndSettle — the success
    // SnackBar's auto-dismiss timer never settles).
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // The camera applied it: the success SnackBar shows and the live address
    // (ip/mask only, no verbose status) is displayed.
    expect(find.text('Network config applied'), findsOneWidget);
    expect(find.textContaining('10.10.1.30'), findsOneWidget);

    await mock.dispose();
  });

  testWidgets('network reloads after connecting through discovery', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final mock = _newMock()..failureRate = 0;
    addTearDown(mock.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bleServiceProvider.overrideWithValue(mock),
          persistedMatchStoreProvider.overrideWithValue(
            const NoPersistedMatchStore(),
          ),
          wifiServiceProvider.overrideWithValue(MockWifiService()),
        ],
        child: const MaterialApp(home: NetworkSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Connect camera'), findsOneWidget);
    await tester.tap(find.text('Connect camera'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(DiscoveryPage), findsOneWidget);
    expect(find.text('sst-cam-0001'), findsOneWidget);
    await tester.tap(find.text('Connect').first);
    await tester.pump();
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(DiscoveryPage), findsNothing);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Ethernet'), findsOneWidget);
    expect(find.text('Connect to a camera first.'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Apply'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Apply'), findsOneWidget);
    await mock.stopScan();
    await mock.disconnect('SST-CAM-001');
  });

  testWidgets(
    'switching cameras clears LAN history and failed reads cannot edit the old camera',
    (tester) async {
      final mock = _SwitchingBleService();
      addTearDown(mock.dispose);
      final container = ProviderContainer(
        overrides: [
          bleServiceProvider.overrideWithValue(mock),
          wifiServiceProvider.overrideWithValue(
            MockWifiService(mockPhoneSsid: null),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.read(activeCameraIdProvider.notifier).state = 'camera-a';
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: NetworkSettingsPage()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('10.0.0.9/24'), findsWidgets);
      expect(
        find.widgetWithText(TextField, 'IP address (CIDR, e.g. 10.0.0.5/24)'),
        findsOneWidget,
      );

      // Switching directly to B must not treat A's Ethernet as B's previous path.
      container.read(activeCameraIdProvider.notifier).state = 'camera-b';
      await tester.pump();
      expect(find.text('10.0.0.9/24'), findsNothing);
      expect(
        find.widgetWithText(TextField, 'IP address (CIDR, e.g. 10.0.0.5/24)'),
        findsNothing,
      );
      await tester.pumpAndSettle();
      expect(
        find.textContaining("Couldn't read the camera's network settings"),
        findsOneWidget,
      );
      expect(find.text('Ethernet'), findsNothing);
      expect(find.text('Apply'), findsNothing);

      // B's subsequent successful read has no Ethernet-loss event to report.
      mock.failB = false;
      container.read(activeCameraIdProvider.notifier).state = null;
      await tester.pump();
      container.read(activeCameraIdProvider.notifier).state = 'camera-b';
      await tester.pumpAndSettle();
      expect(find.textContaining('connect to Wi-Fi'), findsNothing);
      expect(find.text('Ethernet'), findsOneWidget);
    },
  );

  testWidgets('late Apply from camera A cannot replace camera B editor', (
    tester,
  ) async {
    final ble = _DeferredCameraBle()..deferSet = true;
    final (container, _) = await _pumpTwoCameras(tester, ble);
    await tester.scrollUntilVisible(
      find.text('Apply'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Apply'));
    await tester.pump();
    await _switchToB(tester, container);
    ble.setA.complete(
      const NetworkConfigResult(
        config: NetworkConfig(),
        ethernetUp: false,
        ethernetAddress: '',
        wifiUp: false,
        wifiStatus: '',
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('10.0.0.22/24'), findsWidgets);
    expect(find.text('Network config applied'), findsNothing);
  });

  testWidgets('late Apply error from camera A cannot replace camera B editor', (
    tester,
  ) async {
    final ble = _DeferredCameraBle()..deferSet = true;
    final (container, _) = await _pumpTwoCameras(tester, ble);
    await tester.scrollUntilVisible(
      find.text('Apply'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text('Apply'));
    await tester.pump();
    await _switchToB(tester, container);
    ble.setA.completeError(Exception('A secret'));
    await tester.pump();
    await tester.pump();
    expect(find.text('10.0.0.22/24'), findsWidgets);
    expect(find.textContaining("Couldn't save"), findsNothing);
  });

  testWidgets('late bonding on camera A cannot send B credentials to A', (
    tester,
  ) async {
    final ble = _DeferredCameraBle()..deferBond = true;
    final (container, _) = await _pumpTwoCameras(tester, ble);
    await tester.enterText(find.byType(TextField).first, 'A password');
    await tester.tap(find.text('Connect'));
    await tester.pump();
    await _switchToB(tester, container);
    ble.bondA.complete();
    await tester.pump();
    await tester.pump();
    expect(ble.setDevices, isEmpty);
    expect(find.text('10.0.0.22/24'), findsWidgets);
  });

  testWidgets('late provision reply from A cannot change B Wi-Fi state', (
    tester,
  ) async {
    final ble = _DeferredCameraBle()
      ..deferSet = true
      ..bConnectedWifi = true;
    final (container, _) = await _pumpTwoCameras(tester, ble);
    await tester.tap(find.text('Connect'));
    await tester.pump();
    await _switchToB(tester, container);
    ble.setA.complete(
      const NetworkConfigResult(
        config: NetworkConfig(),
        ethernetUp: false,
        ethernetAddress: '',
        wifiUp: false,
        wifiStatus: '',
        inSharedWifi: true,
        currentSsid: 'A-Net',
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('10.0.0.22/24'), findsWidgets);
    expect(find.textContaining('Connected to "B-Net"'), findsOneWidget);
  });

  testWidgets(
    'late provision confirmation on A cannot overwrite B credentials',
    (tester) async {
      final ble = _DeferredCameraBle()
        ..deferWifiConfirm = true
        ..bConnectedWifi = true;
      final (container, _) = await _pumpTwoCameras(
        tester,
        ble,
        probe: _ImmediateProbe(),
      );
      await tester.tap(find.text('Connect'));
      for (var i = 0; i < 5 && ble.wifiConfirms.isEmpty; i++) {
        await tester.pump();
      }
      expect(ble.wifiConfirms, ['camera-a']);
      await _switchToB(tester, container);
      ble.confirmedWifiA.complete(
        const ConfirmPreviewReachableResult(migrationId: 3, inSharedWifi: true),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('10.0.0.22/24'), findsWidgets);
      expect(find.textContaining('Connected to "B-Net"'), findsOneWidget);
    },
  );

  testWidgets('late Ethernet probe on A cannot confirm against B', (
    tester,
  ) async {
    final ble = _DeferredCameraBle()..ethernetHandshake = true;
    final probe = _DeferredProbe();
    final (container, _) = await _pumpTwoCameras(tester, ble, probe: probe);
    await _switchToB(tester, container);
    probe.response.complete(true);
    await tester.pump();
    await tester.pump();
    expect(ble.ethernetConfirms, isEmpty);
    expect(find.text('10.0.0.22/24'), findsWidgets);
  });

  testWidgets('late Ethernet confirmation on A cannot mark B connected', (
    tester,
  ) async {
    final ble = _DeferredCameraBle()
      ..ethernetHandshake = true
      ..deferConfirm = true;
    final (container, _) = await _pumpTwoCameras(
      tester,
      ble,
      probe: _ImmediateProbe(),
    );
    expect(ble.ethernetConfirms, ['camera-a']);
    await _switchToB(tester, container);
    ble.confirmA.complete(
      const ConfirmLanPathResult(
        confirmId: 7,
        committedPath: LanPath.ethernet,
        committed: true,
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('10.0.0.22/24'), findsWidgets);
    expect(find.text('Connected via Ethernet'), findsNothing);
    expect(find.textContaining('reach the camera'), findsNothing);
  });

  testWidgets('late Disconnect from A cannot disable B Wi-Fi', (tester) async {
    final ble = _DeferredCameraBle()
      ..connectedWifi = true
      ..bConnectedWifi = true
      ..deferSet = true;
    final (container, _) = await _pumpTwoCameras(tester, ble);
    await tester.tap(find.text('Disconnect'));
    await tester.pump();
    expect(ble.setDevices, ['camera-a']);
    await _switchToB(tester, container);
    ble.setA.complete(
      const NetworkConfigResult(
        config: NetworkConfig(),
        ethernetUp: false,
        ethernetAddress: '',
        wifiUp: false,
        wifiStatus: '',
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.text('10.0.0.22/24'), findsWidgets);
    expect(find.textContaining('Connected to "B-Net"'), findsOneWidget);
  });

  // --- Toggle-intent preservation (correctness / FR-002) -------------------

  testWidgets(
    'live-up but configured-off ethernet: Apply preserves stored intent '
    '(enabled stays false)',
    (tester) async {
      final mock = _ScriptedBleService(
        // Configured OFF, but the link is physically up.
        getResult: const NetworkConfigResult(
          config: NetworkConfig(ethernet: EthernetUplink(enabled: false)),
          ethernetUp: true,
          ethernetAddress: '10.0.0.9/24',
          wifiUp: false,
          wifiStatus: '',
        ),
      );
      await _pump(tester, mock);

      // The toggle DISPLAYS on (live-derived) ...
      final ethSwitch = tester.widget<Switch>(find.byType(Switch).first);
      expect(ethSwitch.value, isTrue);

      // ... but the user never touched it, so Apply must NOT flip stored intent.
      await tester.tap(find.text('Apply'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      expect(mock.lastSet, isNotNull);
      expect(mock.lastSet!.ethernet.enabled, isFalse);

      await mock.dispose();
    },
  );

  testWidgets('user toggles ethernet on → Apply pushes enabled=true', (
    tester,
  ) async {
    final mock = _ScriptedBleService(
      getResult: const NetworkConfigResult(
        config: NetworkConfig(ethernet: EthernetUplink(enabled: false)),
        ethernetUp: false,
        ethernetAddress: '',
        wifiUp: false,
        wifiStatus: '',
      ),
    );
    await _pump(tester, mock);

    // User explicitly toggles ethernet ON.
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Apply'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(mock.lastSet, isNotNull);
    expect(mock.lastSet!.ethernet.enabled, isTrue);

    await mock.dispose();
  });

  // --- Double-tap Apply (FR-003) -------------------------------------------

  testWidgets('double-tap Apply with no intervening pump → one set call', (
    tester,
  ) async {
    final mock = _ScriptedBleService();
    await _pump(tester, mock);

    // Two taps in the same frame, before the button can re-render disabled.
    await tester.tap(find.text('Apply'));
    await tester.tap(find.text('Apply'), warnIfMissed: false);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(mock.setCalls, 1);

    await mock.dispose();
  });

  // --- Save-error path (T05) -----------------------------------------------

  testWidgets('setNetworkConfig throws → friendly write-failure copy shown '
      '(U8, no raw error)', (tester) async {
    final mock = _ScriptedBleService(setThrows: Exception('boom'));
    await _pump(tester, mock);

    await tester.tap(find.text('Apply'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(
      find.textContaining("Couldn't save the camera's network settings"),
      findsOneWidget,
    );

    await mock.dispose();
  });

  // --- Unsupported (old firmware) path (AC-001) ----------------------------

  testWidgets('getNetworkConfig unsupported → "firmware too old" message', (
    tester,
  ) async {
    final mock = _ScriptedBleService(
      getThrows: const BleNetworkConfigUnsupportedException(),
    );
    await _pump(tester, mock);

    expect(find.textContaining('firmware is too old'), findsOneWidget);

    await mock.dispose();
  });

  testWidgets('setNetworkConfig unsupported → "firmware too old" message', (
    tester,
  ) async {
    final mock = _ScriptedBleService(
      setThrows: const BleNetworkConfigUnsupportedException(),
    );
    await _pump(tester, mock);

    await tester.tap(find.text('Apply'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.textContaining('firmware is too old'), findsOneWidget);

    await mock.dispose();
  });

  // --- Load-error path (T??) -----------------------------------------------

  testWidgets('getNetworkConfig throws → error text shown, no hang', (
    tester,
  ) async {
    final mock = _ScriptedBleService(getThrows: Exception('radio gone'));
    await _pump(tester, mock);

    expect(
      find.textContaining("Couldn't read the camera's network settings"),
      findsOneWidget,
    );

    await mock.dispose();
  });

  // --- DHCP toggle reveals static fields (T06) -----------------------------

  testWidgets('DHCP toggle off reveals static IP/gateway/DNS fields', (
    tester,
  ) async {
    final mock = _newMock();
    await _pump(tester, mock);

    // Enable ethernet so its DHCP toggle + fields are visible.
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();

    // Static fields hidden while DHCP is on.
    expect(
      find.widgetWithText(TextField, 'IP address (CIDR, e.g. 10.0.0.5/24)'),
      findsNothing,
    );

    // Toggle DHCP off (the SwitchListTile labelled 'Automatic (DHCP)').
    await tester.tap(find.text('Automatic (DHCP)').first);
    await tester.pumpAndSettle();

    expect(
      find.widgetWithText(TextField, 'IP address (CIDR, e.g. 10.0.0.5/24)'),
      findsOneWidget,
    );
    expect(find.widgetWithText(TextField, 'Gateway'), findsWidgets);
    expect(find.widgetWithText(TextField, 'DNS'), findsWidgets);

    await mock.dispose();
  });
}
