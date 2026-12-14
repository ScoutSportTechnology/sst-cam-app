import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sst_cam_app/core/ble/ble_providers.dart';
import 'package:sst_cam_app/core/theme/tokens.dart';
import 'package:sst_cam_app/core/widgets/wf_card.dart';
import 'package:sst_cam_app/features/discovery/discovery_page.dart';
import 'package:sst_cam_app/mock/emulator/mock_ble_service.dart';

void main() {
  testWidgets('discovery help is readable on its actual card surface', (
    tester,
  ) async {
    final ble = MockBleService(scanDeviceAppearDelays: const []);
    addTearDown(ble.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [bleServiceProvider.overrideWithValue(ble)],
        child: const MaterialApp(home: DiscoveryPage()),
      ),
    );
    await tester.pump();
    final help = find.text('• Check Bluetooth permission for this app');
    final note = tester.widget<WfNote>(
      find.ancestor(of: help, matching: find.byType(WfNote)),
    );
    expect(note.style?.fontSize, 14);
    expect(note.style?.color, T.ink2);
    final heading = tester.widget<Text>(find.text("Can't see your camera?"));
    expect(heading.style?.fontSize, 16);
    await ble.stopScan();
  });
}
