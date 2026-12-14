import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sst_cam_app/features/settings/users/users_state.dart'
    show activeUserProvider;
import 'package:sst_cam_app/features/teams/roster/roster_tab.dart';
import 'package:sst_cam_app/features/teams/teams_state.dart';

import '../../../test_helpers.dart';

void main() {
  final db = useInMemoryDb();

  Future<void> showRoster(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...dbOverrides(db),
          activeUserProvider.overrideWith((_) => 'user-1'),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                final teams = ref.watch(teamsControllerProvider).valueOrNull;
                if (teams == null) return const SizedBox();
                return RosterTab(
                  team: teams.singleWhere((team) => team.id == 'nr-u14'),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> swipePlayer(WidgetTester tester) async {
    await tester.drag(
      find.byKey(const ValueKey('player-nr-u14-7')),
      const Offset(-600, 0),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('canceling a player swipe retains the player', (tester) async {
    await showRoster(tester);
    await swipePlayer(tester);

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(
      (await db.value.teamsDao.getPlayersForTeam(
        'nr-u14',
      )).any((player) => player.number == 7),
      isTrue,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('A. Patel'), findsOneWidget);
    expect(
      (await db.value.teamsDao.getPlayersForTeam(
        'nr-u14',
      )).any((player) => player.number == 7),
      isTrue,
    );
  });

  testWidgets('confirming a player swipe deletes the player', (tester) async {
    await showRoster(tester);
    await swipePlayer(tester);

    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(
      (await db.value.teamsDao.getPlayersForTeam(
        'nr-u14',
      )).any((player) => player.number == 7),
      isFalse,
    );
    expect(find.text('A. Patel'), findsNothing);
  });
}
