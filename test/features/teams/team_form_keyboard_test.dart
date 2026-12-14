import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sst_cam_app/features/teams/team_form_sheet.dart';

void main() {
  testWidgets('later team field and Create remain reachable above keyboard', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.view.resetViewInsets();
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showTeamFormSheet(context),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();

    final shortName = find.byType(TextField).last;
    await tester.ensureVisible(shortName);
    await tester.tap(shortName);
    await tester.pumpAndSettle();
    expect(tester.getBottomLeft(shortName).dy, lessThanOrEqualTo(480));

    await tester.ensureVisible(find.text('Create'));
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.text('Create')).dy,
      lessThanOrEqualTo(480),
    );
  });
}
