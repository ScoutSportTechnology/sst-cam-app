// Match landing filter chips widget tests.
//
// Seed data: user-1 has upcoming matches only on nr-u14 (Soccer).
// We insert an extra upcoming match for a Basketball team (rd-utd, but we
// update its sport in the DB) to exercise sport chip filtering.
//
// IMPORTANT: MatchPage has a Timer.periodic (1 Hz) — never use pumpAndSettle.
// All pumps are explicit Duration-based calls.
//
// Cases:
//   1. With 2 matches of different teams, both visible initially.
//   2. Tap a sport chip → only matching sport visible.
//   3. Clear chip (tap "All") → both visible again.
//   4. Text search by opponent name filters correctly.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sst_cam_app/mock/emulator/mock_ble_service.dart';
import 'package:sst_cam_app/core/models/device.dart';
import 'package:sst_cam_app/features/match/match_page.dart';
import 'package:sst_cam_app/features/match/session/session_state.dart'
    show sessionNoticeProvider;
import 'package:sst_cam_app/features/camera/camera_state.dart'
    show activeCameraIdProvider;
import 'package:sst_cam_app/features/settings/users/users_state.dart'
    show activeUserProvider;
import 'package:sst_cam_app/core/ble/ble_providers.dart';

import '../../test_helpers.dart';

const _kFakeDeviceId = 'SST-CAM-001';

MockBleService _newMock() => MockBleService(
  scanDeviceAppearDelays: const [Duration.zero],
  connectionDelay: Duration.zero,
  failureRate: 0.0,
  randomSeed: 1,
);

Widget _buildHarness(DbRef db, MockBleService service, {String? notice}) {
  return ProviderScope(
    overrides: [
      ...dbOverrides(db),
      bleServiceProvider.overrideWithValue(service),
      activeCameraIdProvider.overrideWith((_) => _kFakeDeviceId),
      connectionStateProvider(_kFakeDeviceId).overrideWith(
        (_) => Stream<CameraConnectionState>.value(
          CameraConnectionState.connected,
        ),
      ),
      activeUserProvider.overrideWith((_) => 'user-1'),
      if (notice != null) sessionNoticeProvider.overrideWith((_) => notice),
    ],
    child: const MaterialApp(home: MatchPage()),
  );
}

/// Pump enough for Drift stream + Riverpod to emit the first snapshot.
Future<void> _pumpLanding(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  final db = useInMemoryDb();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'active_user_id': 'user-1'});

    // Insert a Basketball team and one upcoming match for it.
    // rd-utd is 'Soccer' in seed; we add a new basketball team instead.
    await db.value.teamsDao.insertTeam(
      TeamsTableCompanion.insert(
        id: 'bball-team',
        userId: 'user-1',
        name: 'Riverside Ballers',
        shortName: 'RBB',
        sport: 'Basketball',
      ),
    );
    await db.value.teamsDao.insertTeamMatch(
      TeamMatchesTableCompanion.insert(
        id: 'bball-up1',
        teamId: 'bball-team',
        opponent: 'vs Hoopsters',
        date: 'Jun 01',
        result: '',
        kind: 'upcoming',
        numPeriods: 4,
        periodLengthSeconds: 12 * 60,
      ),
    );
  });

  group('Match landing filter chips', () {
    testWidgets(
      'empty landing points to Library and avoids duplicate add FAB',
      (tester) async {
        final mock = _newMock();
        addTearDown(mock.dispose);
        await db.value.delete(db.value.teamMatchesTable).go();
        await tester.pumpWidget(_buildHarness(db, mock));
        await _pumpLanding(tester);
        expect(find.text('Schedule a match'), findsOneWidget);
        expect(find.text('Record a training session'), findsOneWidget);
        expect(
          find.textContaining(
            'Past matches are in the Library and Teams tabs.',
          ),
          findsOneWidget,
        );
        expect(find.byType(FloatingActionButton), findsNothing);
      },
    );

    testWidgets('populated landing retains the add chooser FAB', (
      tester,
    ) async {
      final mock = _newMock();
      addTearDown(mock.dispose);
      await tester.pumpWidget(_buildHarness(db, mock));
      await _pumpLanding(tester);
      expect(find.byType(FloatingActionButton), findsOneWidget);
    });
    testWidgets('1. All matches from different sports visible initially', (
      tester,
    ) async {
      final mock = _newMock();
      addTearDown(mock.dispose);

      await tester.pumpWidget(_buildHarness(db, mock));
      await _pumpLanding(tester);

      // Should see both matches: soccer and basketball.
      expect(find.textContaining('vs Eastfield FC'), findsWidgets);
      expect(find.textContaining('vs Hoopsters'), findsWidgets);
    });

    testWidgets('2. Selecting Soccer via picker hides Basketball match', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(800, 1400));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final mock = _newMock();
      addTearDown(mock.dispose);

      await tester.pumpWidget(_buildHarness(db, mock));
      await _pumpLanding(tester);

      // Open the sport picker.
      await tester.tap(find.text('All sports'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Select "Soccer" in the sheet.
      await tester.tap(find.text('Soccer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      // Soccer matches still visible.
      expect(find.textContaining('vs Eastfield FC'), findsWidgets);
      // Basketball match gone.
      expect(find.textContaining('vs Hoopsters'), findsNothing);
    });

    testWidgets(
      '3. Selecting "All" from picker after sport filter restores all matches',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(800, 1400));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final mock = _newMock();
        addTearDown(mock.dispose);

        await tester.pumpWidget(_buildHarness(db, mock));
        await _pumpLanding(tester);

        // Apply Soccer filter via picker.
        await tester.tap(find.text('All sports'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        await tester.tap(find.text('Soccer'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.textContaining('vs Hoopsters'), findsNothing);

        // Open the picker again (button now shows "Soccer").
        await tester.tap(find.text('Soccer'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // Tap "All" to clear the filter.
        await tester.tap(find.text('All'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        // Both matches visible again.
        expect(find.textContaining('vs Eastfield FC'), findsWidgets);
        expect(find.textContaining('vs Hoopsters'), findsWidgets);
      },
    );

    testWidgets('search clear is a labeled 48dp button and clears the query', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final mock = _newMock();
      addTearDown(mock.dispose);
      await tester.pumpWidget(_buildHarness(db, mock));
      await _pumpLanding(tester);

      await tester.enterText(find.byType(TextField).first, 'Hoopsters');
      await tester.pump();
      final clear = find.byWidgetPredicate(
        (w) => w is IconButton && w.tooltip == 'Clear match search',
      );
      expect(clear, findsOneWidget);
      expect(
        tester.getSemantics(clear),
        matchesSemantics(
          label: 'Clear match search',
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
          hasEnabledState: true,
          isEnabled: true,
          tooltip: 'Clear match search',
        ),
      );
      expect(tester.getSize(clear).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(clear).height, greaterThanOrEqualTo(48));
      await tester.tap(clear);
      await tester.pump();
      expect(find.textContaining('vs Eastfield FC'), findsWidgets);
      expect(find.textContaining('vs Hoopsters'), findsWidgets);
      handle.dispose();
    });

    testWidgets('landing notice dismissal is labeled and clears the notice', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final mock = _newMock();
      addTearDown(mock.dispose);
      await tester.pumpWidget(
        _buildHarness(db, mock, notice: 'Match ended while away.'),
      );
      await _pumpLanding(tester);
      final dismiss = find.byWidgetPredicate(
        (w) => w is IconButton && w.tooltip == 'Dismiss match notice',
      );
      expect(dismiss, findsOneWidget);
      expect(
        tester.getSemantics(dismiss),
        matchesSemantics(
          label: 'Dismiss match notice',
          isButton: true,
          hasTapAction: true,
          hasFocusAction: true,
          isFocusable: true,
          hasEnabledState: true,
          isEnabled: true,
          tooltip: 'Dismiss match notice',
        ),
      );
      expect(tester.getSize(dismiss).height, greaterThanOrEqualTo(48));
      await tester.tap(dismiss);
      await tester.pump();
      expect(find.text('Match ended while away.'), findsNothing);
      handle.dispose();
    });

    testWidgets('4. Text search by opponent name filters correctly', (
      tester,
    ) async {
      final mock = _newMock();
      addTearDown(mock.dispose);

      await tester.pumpWidget(_buildHarness(db, mock));
      await _pumpLanding(tester);

      // Both visible initially.
      expect(find.textContaining('vs Eastfield FC'), findsWidgets);
      expect(find.textContaining('vs Hoopsters'), findsWidgets);

      // Type in the search field.
      final searchField = find.byType(TextField).first;
      await tester.tap(searchField);
      await tester.enterText(searchField, 'Hoopsters');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Only basketball match visible.
      expect(find.textContaining('vs Hoopsters'), findsWidgets);
      expect(find.textContaining('vs Eastfield FC'), findsNothing);

      // Clear query.
      await tester.enterText(searchField, '');
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // Both back.
      expect(find.textContaining('vs Eastfield FC'), findsWidgets);
      expect(find.textContaining('vs Hoopsters'), findsWidgets);
    });
  });
}
