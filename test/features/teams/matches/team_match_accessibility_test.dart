import "dart:ui" show Tristate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sst_cam_app/core/models/team.dart';
import 'package:sst_cam_app/features/teams/matches/team_match_form_sheet.dart';
import '../../../test_helpers.dart';

void main() {
  final db = useInMemoryDb();
  testWidgets(
    'match kind and custom opponent expose selected buttons with 48dp targets',
    (tester) async {
      final handle = tester.ensureSemantics();
      tester.view.physicalSize = const Size(1200, 1800);
      tester.view.devicePixelRatio = 1;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: dbOverrides(db),
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showTeamMatchFormSheet(
                    context,
                    team: const TeamRecord(
                      id: 'a',
                      name: 'A',
                      shortName: 'A',
                      sport: 'Soccer',
                      roster: [],
                    ),
                  ),
                  child: const Text('Open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      final upcoming = find.bySemanticsLabel('Upcoming');
      expect(tester.getSemantics(upcoming).flagsCollection.isButton, isTrue);
      expect(
        tester.getSemantics(upcoming).flagsCollection.isSelected ==
            Tristate.isTrue,
        isTrue,
      );
      expect(tester.getSize(upcoming).height, greaterThanOrEqualTo(48));
      final other = find.bySemanticsLabel('Other (custom name)');
      expect(tester.getSemantics(other).flagsCollection.isButton, isTrue);
      expect(tester.getSize(other).height, greaterThanOrEqualTo(48));
      final custom = find.bySemanticsLabel('Custom…');
      expect(tester.getSemantics(custom).flagsCollection.isButton, isTrue);
      expect(
        tester.getSemantics(custom).flagsCollection.isSelected,
        Tristate.isTrue,
      );
      expect(tester.getSize(custom).height, greaterThanOrEqualTo(48));
      handle.dispose();
    },
  );
}
