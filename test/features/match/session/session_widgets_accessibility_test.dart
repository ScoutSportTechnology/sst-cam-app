import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sst_cam_app/features/match/session/session_state.dart'
    show sessionNoticeProvider;
import 'package:sst_cam_app/features/match/session/session_widgets.dart';

void main() {
  testWidgets('session back has a labeled 48dp keyboard-operable target', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    var backs = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SessionTopBar(
            indicator: 'READY',
            indicatorColor: Colors.green,
            clock: '00:00',
            onBack: () => backs++,
          ),
        ),
      ),
    );
    final back = find.byWidgetPredicate(
      (w) => w is IconButton && w.tooltip == 'Back to upcoming matches',
    );
    expect(back, findsOneWidget);
    expect(
      tester.getSemantics(back),
      matchesSemantics(
        label: 'Back to upcoming matches',
        isButton: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
        hasEnabledState: true,
        isEnabled: true,
        tooltip: 'Back to upcoming matches',
      ),
    );
    expect(tester.getSize(back).width, greaterThanOrEqualTo(48));
    expect(tester.getSize(back).height, greaterThanOrEqualTo(48));
    await tester.tap(back);
    expect(backs, 1);
    handle.dispose();
  });

  testWidgets('session notice dismiss exposes button role and clears notice', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final container = ProviderContainer();
    addTearDown(container.dispose);
    container.read(sessionNoticeProvider.notifier).state = 'Recording stopped.';
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: SessionNoticeBanner())),
      ),
    );
    final dismiss = find.byWidgetPredicate(
      (w) => w is IconButton && w.tooltip == 'Dismiss session notice',
    );
    expect(dismiss, findsOneWidget);
    expect(
      tester.getSemantics(dismiss),
      matchesSemantics(
        label: 'Dismiss session notice',
        isButton: true,
        hasTapAction: true,
        hasFocusAction: true,
        isFocusable: true,
        hasEnabledState: true,
        isEnabled: true,
        tooltip: 'Dismiss session notice',
      ),
    );
    expect(tester.getSize(dismiss).height, greaterThanOrEqualTo(48));
    await tester.tap(dismiss);
    await tester.pump();
    expect(container.read(sessionNoticeProvider), isNull);
    handle.dispose();
  });
}
