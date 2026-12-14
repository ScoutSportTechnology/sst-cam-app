import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sst_cam_app/core/ble/ble_providers.dart';
import 'package:sst_cam_app/core/models/device.dart';
import 'package:sst_cam_app/core/models/telemetry.dart';
import 'package:sst_cam_app/core/widgets/indicators.dart';
import 'package:sst_cam_app/features/camera/camera_state.dart'
    show activeCameraIdProvider;
import 'package:sst_cam_app/features/match/match_state.dart';
import 'package:sst_cam_app/features/match/session/session_screen.dart';
import 'package:sst_cam_app/features/match/session/session_widgets.dart';
import 'package:sst_cam_app/mock/emulator/mock_ble_service.dart';

void main() {
  testWidgets('session screen reads the selected camera telemetry battery', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final service = MockBleService(advertiseDevices: false);
    addTearDown(service.dispose);
    const selected = 'camera-a';
    const other = 'camera-b';
    DeviceTelemetry telemetry(int battery) => DeviceTelemetry(
      storageFreeBytes: 1024,
      storageTotalBytes: 2048,
      wifiState: WifiState.connected,
      internetReachable: true,
      tempCelsius: 40,
      ramUsedPct: 50,
      cpuUsedPct: 50,
      uptimeSeconds: 100,
      isRecording: false,
      isStreaming: false,
      batteryLevelPct: battery,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bleServiceProvider.overrideWithValue(service),
          activeCameraIdProvider.overrideWith((_) => selected),
          connectionStateProvider(selected).overrideWith(
            (_) => Stream.value(CameraConnectionState.disconnected),
          ),
          telemetryProvider(
            selected,
          ).overrideWith((_) => Stream.value(telemetry(45))),
          telemetryProvider(
            other,
          ).overrideWith((_) => Stream.value(telemetry(82))),
        ],
        child: MaterialApp(
          home: SessionScreen(
            match: UpcomingMatch(
              team: const TeamRecord(
                id: 'team',
                name: 'Team',
                shortName: 'T',
                sport: 'Soccer',
                roster: [],
              ),
              match: const TeamMatch(
                id: 'match',
                opponent: 'Other',
                date: '2026-12-14',
                result: '',
                clips: 0,
                sizeMb: 0,
              ),
            ),
            onLeave: () {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('45%'), findsOneWidget);
    expect(find.text('82%'), findsNothing);
    expect(find.text('78%'), findsNothing);

    ProviderScope.containerOf(
      tester.element(find.byType(SessionScreen)),
    ).read(activeCameraIdProvider.notifier).state = null;
    await tester.pump();
    expect(find.text('—'), findsOneWidget);
    expect(find.text('45%'), findsNothing);
  });

  testWidgets('session top bar shows unknown battery when no reading exists', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SessionTopBar(
            indicator: 'READY',
            indicatorColor: Colors.green,
            clock: '00:00',
          ),
        ),
      ),
    );

    expect(find.text('—'), findsOneWidget);
    expect(find.text('78%'), findsNothing);
    expect(find.byType(BatteryIndicator), findsNothing);
  });

  testWidgets('session top bar shows the reported percentage and fill', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SessionTopBar(
            indicator: 'READY',
            indicatorColor: Colors.green,
            clock: '00:00',
            batteryLevelPct: 45,
          ),
        ),
      ),
    );

    expect(find.text('45%'), findsOneWidget);
    expect(
      tester.widget<BatteryIndicator>(find.byType(BatteryIndicator)).level,
      0.45,
    );
    expect(find.text('78%'), findsNothing);
  });
}
