import "dart:ui" show Tristate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:sst_cam_app/features/teams/teams_page.dart';
import 'package:sst_cam_app/features/teams/teams_state.dart';
import 'package:sst_cam_app/features/settings/users/users_state.dart'
    show activeUserProvider;
import 'package:shared_preferences/shared_preferences.dart';
import '../../test_helpers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sst_cam_app/core/models/team.dart';
import 'package:sst_cam_app/features/teams/team_form_sheet.dart';
import 'package:sst_cam_app/features/teams/roster/player_form_sheet.dart';

Future<void> _open(
  WidgetTester tester,
  Future<Object?> Function(BuildContext) show,
) async {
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
            onPressed: () => show(context),
            child: const Text('Open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void _checkChoice(WidgetTester tester, String label, bool selected) {
  final choice = find.bySemanticsLabel(label);
  final node = tester.getSemantics(choice);
  expect(node.flagsCollection.isButton, isTrue);
  expect(
    node.flagsCollection.isSelected == Tristate.isTrue,
    selected ? isTrue : isFalse,
  );
  final size = tester.getSize(choice);
  expect(size.width, greaterThanOrEqualTo(48));
  expect(size.height, greaterThanOrEqualTo(48));
  expect(
    find.descendant(of: choice, matching: find.byType(InkWell)),
    findsWidgets,
  );
}

void main() {
  final db = useInMemoryDb();
  testWidgets('search clear button is named and 48dp; clears query', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...dbOverrides(db),
          activeUserProvider.overrideWith((_) => 'user-1'),
        ],
        child: const MaterialApp(home: TeamsPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Rovers');
    await tester.pump();
    final clear = find.byTooltip('Clear search');
    expect(clear, findsOneWidget);
    expect(tester.getSemantics(clear).flagsCollection.isButton, isTrue);
    expect(tester.getSize(clear).width, greaterThanOrEqualTo(48));
    expect(tester.getSize(clear).height, greaterThanOrEqualTo(48));
    await tester.tap(clear);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      isEmpty,
    );
    expect(find.byTooltip('Clear search'), findsNothing);
    handle.dispose();
  });
  testWidgets(
    'team sport and color options expose selection and 48dp focus targets',
    (tester) async {
      final handle = tester.ensureSemantics();
      await _open(tester, (context) => showTeamFormSheet(context));
      _checkChoice(tester, 'Soccer', true);
      _checkChoice(tester, 'None', true);
      _checkChoice(tester, 'Blue', false);
      await tester.tap(find.bySemanticsLabel('Blue'));
      await tester.pumpAndSettle();
      _checkChoice(tester, 'Blue', true);
      handle.dispose();
    },
  );

  testWidgets('player positions expose selection and 48dp focus targets', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _open(tester, (context) => showPlayerFormSheet(context));
    _checkChoice(tester, kPlayerPositions.first, true);
    _checkChoice(tester, kPlayerPositions.last, false);
    handle.dispose();
  });
}
