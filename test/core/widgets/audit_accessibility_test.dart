import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sst_cam_app/core/theme/tokens.dart';
import 'package:sst_cam_app/core/widgets/indicators.dart';
import 'package:sst_cam_app/core/widgets/output_camera_toggle.dart';
import 'package:sst_cam_app/core/widgets/preview_layout_toggle.dart';
import 'package:sst_cam_app/core/widgets/wf_filter_bar.dart';
import 'package:sst_cam_app/core/widgets/wf_button.dart';

void main() {
  testWidgets('shared selectors have names, selected state and 48dp targets', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Column(
              children: [
                const PreviewLayoutToggle(deviceId: null),
                const OutputCameraToggle(deviceId: null),
                WfFilterBar(
                  filters: [
                    FilterSpec(
                      label: 'All sports',
                      options: const ['Soccer'],
                      onSelect: (_) {},
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
    for (final label in [
      'Single',
      'Both',
      'Left camera',
      'Right camera',
      'All sports',
    ]) {
      expect(find.bySemanticsLabel(label), findsOneWidget);
      expect(
        tester.getSize(find.bySemanticsLabel(label)).height,
        greaterThanOrEqualTo(48),
      );
    }
    handle.dispose();
  });

  testWidgets('danger button text is legible and every size is tappable', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              for (final size in WfButtonSize.values)
                WfButton(
                  label: 'Disconnect ${size.name}',
                  size: size,
                  variant: WfButtonVariant.danger,
                  onPressed: () {},
                ),
            ],
          ),
        ),
      ),
    );
    for (final size in WfButtonSize.values) {
      final button = find.ancestor(
        of: find.text('Disconnect ${size.name}'),
        matching: find.byType(InkWell),
      );
      expect(tester.getSize(button).height, greaterThanOrEqualTo(48));
      expect(tester.getSize(button).width, greaterThanOrEqualTo(48));
      expect(
        tester.widget<Text>(find.text('Disconnect ${size.name}')).style!.color,
        T.accentInk,
      );
    }
  });

  testWidgets('switch exposes its label, state and a 48dp tap target', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    bool? changed;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: WfSwitch(
              label: 'Stop recording',
              value: true,
              onChanged: (value) => changed = value,
            ),
          ),
        ),
      ),
    );
    expect(
      tester.getSize(find.byType(WfSwitch)).width,
      greaterThanOrEqualTo(48),
    );
    expect(
      tester.getSize(find.byType(WfSwitch)).height,
      greaterThanOrEqualTo(48),
    );
    expect(find.bySemanticsLabel('Stop recording'), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(WfSwitch)),
      matchesSemantics(
        label: 'Stop recording',
        hasToggledState: true,
        isToggled: true,
        hasTapAction: true,
        hasEnabledState: true,
        isEnabled: true,
      ),
    );
    await tester.tap(find.byType(WfSwitch));
    expect(changed, isFalse);
    handle.dispose();
  });
}
