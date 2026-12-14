import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sst_cam_app/core/ble/ble_providers.dart';
import 'package:sst_cam_app/core/models/device.dart';
import 'package:sst_cam_app/core/widgets/live_preview_view.dart';
import 'package:sst_cam_app/core/widgets/wf_button.dart';
import 'package:sst_cam_app/features/camera/camera_state.dart'
    show activeCameraIdProvider;
import 'package:sst_cam_app/features/camera/main_page.dart';
import 'package:sst_cam_app/mock/emulator/mock_ble_service.dart';

void main() {
  testWidgets('disconnected hero does not promise a live thumbnail', (
    tester,
  ) async {
    final ble = MockBleService();
    addTearDown(ble.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [bleServiceProvider.overrideWithValue(ble)],
        child: const MaterialApp(home: MainPage()),
      ),
    );
    expect(find.text('NO CAMERA'), findsOneWidget);
    expect(find.text('LIVE THUMBNAIL'), findsNothing);
    expect(find.widgetWithText(WfButton, 'Connect camera'), findsOneWidget);
  });

  testWidgets('connected hero prioritizes match and keeps preview secondary', (
    tester,
  ) async {
    const id = 'SST-CAM-001';
    final ble = MockBleService();
    addTearDown(ble.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bleServiceProvider.overrideWithValue(ble),
          activeCameraIdProvider.overrideWith((_) => id),
          connectionStateProvider(
            id,
          ).overrideWith((_) => Stream.value(CameraConnectionState.connected)),
        ],
        child: const MaterialApp(home: MainPage()),
      ),
    );
    await tester.pump();

    final preview = tester.widget<LivePreviewView>(
      find.byType(LivePreviewView),
    );
    expect(preview.height, 160);
    expect(preview.label, 'PREVIEW');
    final match = tester.widget<WfButton>(
      find.widgetWithText(WfButton, 'Open match'),
    );
    final disconnect = tester.widget<WfButton>(
      find.widgetWithText(WfButton, 'Disconnect'),
    );
    expect(match.variant, WfButtonVariant.primary);
    expect(disconnect.variant, WfButtonVariant.text);
    expect(
      tester.getTopLeft(find.widgetWithText(WfButton, 'Open match')).dy,
      lessThan(tester.getTopLeft(find.widgetWithText(WfButton, 'Preview')).dy),
    );
    expect(match.onPressed, isNotNull);
    expect(disconnect.onPressed, isNotNull);
  });
}
