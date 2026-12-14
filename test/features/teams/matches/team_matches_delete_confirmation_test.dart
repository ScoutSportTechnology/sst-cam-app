import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sst_cam_app/features/match/session/session_state.dart'
    show liveMatchProvider;
import 'package:sst_cam_app/features/teams/matches/team_matches_tab.dart';
import 'package:sst_cam_app/features/teams/teams_state.dart';

import '../../../test_helpers.dart';

void main() {
  final db = useInMemoryDb();

  Future<void> showMatches(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: dbOverrides(db),
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) {
                final matches = ref
                    .watch(teamMatchesProvider('nr-u14'))
                    .valueOrNull;
                if (matches == null) return const SizedBox();
                return TeamMatchesTab(teamId: 'nr-u14', matches: matches);
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> swipeMatch(WidgetTester tester) async {
    await tester.drag(
      find.byKey(const ValueKey('match-$seedMatchUp1Id')),
      const Offset(-600, 0),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('canceling a match swipe retains the match', (tester) async {
    await showMatches(tester);
    await swipeMatch(tester);

    expect(find.byType(AlertDialog), findsOneWidget);
    expect(await db.value.teamsDao.getMatchById(seedMatchUp1Id), isNotNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('match-$seedMatchUp1Id')), findsOneWidget);
    expect(await db.value.teamsDao.getMatchById(seedMatchUp1Id), isNotNull);
  });

  testWidgets('live match cannot be swiped away before finalization', (
    tester,
  ) async {
    await showMatches(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(TeamMatchesTab)),
    );
    container
        .read(liveMatchProvider.notifier)
        .loadFromUpcoming(
          matchId: seedMatchUp1Id,
          teamShortName: 'NRA',
          teamName: 'Rovers',
          opponent: 'Rivals',
          numPeriods: 2,
          periodLengthSeconds: 120,
        );
    container.read(liveMatchProvider.notifier).startPeriod();
    await tester.pump();
    await swipeMatch(tester);
    expect(find.byType(AlertDialog), findsNothing);
    expect(await db.value.teamsDao.getMatchById(seedMatchUp1Id), isNotNull);
    expect(find.byKey(const ValueKey('match-$seedMatchUp1Id')), findsOneWidget);
  });

  testWidgets('confirmation explains clips will be deleted', (tester) async {
    await showMatches(tester);
    await swipeMatch(tester);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.textContaining('clips will be permanently deleted'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
  });

  testWidgets('confirming a match swipe deletes the match', (tester) async {
    await showMatches(tester);
    await swipeMatch(tester);

    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(await db.value.teamsDao.getMatchById(seedMatchUp1Id), isNull);
    expect(find.byKey(const ValueKey('match-$seedMatchUp1Id')), findsNothing);
  });
}
