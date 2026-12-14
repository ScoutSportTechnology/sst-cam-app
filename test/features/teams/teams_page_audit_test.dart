import 'package:drift/drift.dart' show Value;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sst_cam_app/features/settings/users/users_state.dart'
    show activeUserProvider;
import 'package:sst_cam_app/features/teams/teams_page.dart';

import '../../test_helpers.dart';

void main() {
  final db = useInMemoryDb();

  Future<void> showTeams(WidgetTester tester, String userId) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...dbOverrides(db),
          activeUserProvider.overrideWith((_) => userId),
        ],
        child: const MaterialApp(home: TeamsPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('empty Teams shows only the add CTA without empty filters', (
    tester,
  ) async {
    await showTeams(tester, 'user-2');
    expect(find.text('No teams yet'), findsOneWidget);
    expect(find.text('+ Add a new team'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('All sports'), findsNothing);

    await tester.tap(find.text('+ Add a new team'));
    await tester.pumpAndSettle();
    expect(find.text('Add team'), findsOneWidget);
  });

  testWidgets('a filtered-out team keeps search and the add FAB', (
    tester,
  ) async {
    await showTeams(tester, 'user-1');
    await tester.enterText(find.byType(TextField), 'unmatched');
    await tester.pumpAndSettle();
    expect(find.text('No teams match your filters'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('one roster member is labeled one player', (tester) async {
    await db.value.teamsDao.insertTeam(
      TeamsTableCompanion.insert(
        id: 'single',
        userId: 'user-2',
        name: 'Single Team',
        shortName: 'ONE',
        sport: 'Soccer',
        hidden: const Value(false),
      ),
    );
    await db.value.teamsDao.insertPlayer(
      PlayersTableCompanion.insert(
        teamId: 'single',
        number: 1,
        name: 'Alex',
        position: 'Forward',
      ),
    );
    await showTeams(tester, 'user-2');
    expect(find.text('Single Team'), findsOneWidget);
    expect(find.text('1 player · Soccer'), findsOneWidget);
    expect(find.text('1 players · Soccer'), findsNothing);
  });
}
