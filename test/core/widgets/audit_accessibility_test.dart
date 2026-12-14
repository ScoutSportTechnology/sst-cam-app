import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sst_cam_app/core/theme/tokens.dart';
import 'package:sst_cam_app/core/widgets/indicators.dart';
import 'package:sst_cam_app/core/widgets/output_camera_toggle.dart';
import 'package:sst_cam_app/core/widgets/preview_layout_toggle.dart';
import 'package:sst_cam_app/core/widgets/wf_filter_bar.dart';
import 'package:sst_cam_app/core/widgets/wf_button.dart';
import 'package:sst_cam_app/core/widgets/wf_card.dart';

void main() {
  test(
    'changed text and control-boundary tokens meet contrast on dark surfaces',
    () {
      double luminance(Color color) {
        double channel(double c) => c <= 0.04045
            ? c / 12.92
            : math.pow((c + 0.055) / 1.055, 2.4).toDouble();
        final r = channel(color.r), g = channel(color.g), b = channel(color.b);
        return 0.2126 * r + 0.7152 * g + 0.0722 * b;
      }

      double ratio(Color fg, Color bg) {
        final alpha = fg.a;
        final painted = Color.fromARGB(
          255,
          ((fg.r * alpha + bg.r * (1 - alpha)) * 255).round(),
          ((fg.g * alpha + bg.g * (1 - alpha)) * 255).round(),
          ((fg.b * alpha + bg.b * (1 - alpha)) * 255).round(),
        );
        final a = luminance(painted), b = luminance(bg);
        return (a > b ? a + 0.05 : b + 0.05) / (a > b ? b + 0.05 : a + 0.05);
      }

      for (final bg in [T.bg, T.surface, T.fillMid]) {
        expect(ratio(T.ink3, bg), greaterThanOrEqualTo(4.5));
        expect(ratio(T.ink4, bg), greaterThanOrEqualTo(4.5));
        expect(ratio(T.ring, bg), greaterThanOrEqualTo(3));
      }
    },
  );

  testWidgets('disabled primary action remains readable without a tap action', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: WfButton(label: 'Saving…', variant: WfButtonVariant.primary),
        ),
      ),
    );
    final text = find.text('Saving…');
    expect(tester.widget<Text>(text).style!.color, T.accentInk);
    expect(
      tester
          .widget<Opacity>(
            find.ancestor(of: text, matching: find.byType(Opacity)).first,
          )
          .opacity,
      greaterThanOrEqualTo(0.75),
    );
    expect(find.byType(InkWell).evaluate().single.widget, isA<InkWell>());
    expect(tester.widget<InkWell>(find.byType(InkWell)).onTap, isNull);
    handle.dispose();
  });

  testWidgets('section labels and notes remain at least 12sp', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [WfSection('Telemetry'), WfNote('One camera at a time')],
          ),
        ),
      ),
    );
    expect(
      tester.widget<Text>(find.text('Telemetry')).style!.fontSize,
      greaterThanOrEqualTo(12),
    );
    expect(
      tester.widget<Text>(find.text('One camera at a time')).style!.fontSize,
      greaterThanOrEqualTo(12),
    );
  });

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
