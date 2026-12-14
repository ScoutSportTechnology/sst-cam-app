import "dart:ui" show Tristate;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sst_cam_app/core/models/team.dart';
import 'package:sst_cam_app/features/settings/sport_presets/sport_preset_form_sheet.dart';

void main() {
  testWidgets(
    'sport setup choices have selectable button semantics and 48dp targets',
    (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.physicalSize = const Size(1200, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showSportPresetFormSheet(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final first = find.bySemanticsLabel(kSports.first);
      expect(tester.getSemantics(first).flagsCollection.isButton, isTrue);
      expect(
        tester.getSemantics(first).flagsCollection.isSelected ==
            Tristate.isTrue,
        isTrue,
      );
      expect(tester.getSize(first).height, greaterThanOrEqualTo(48));
      handle.dispose();
    },
  );
}
