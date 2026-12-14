import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sst_cam_app/features/match/session/session_controls.dart';
import 'package:sst_cam_app/features/match/session/session_modals.dart';
import 'package:sst_cam_app/features/match/session/session_state.dart';

void main() {
  testWidgets('timer and recording actions name the control they affect', (
    tester,
  ) async {
    final running = LiveMatchState.initial.copyWith(
      phase: MatchPhase.period,
      timer: MatchTimer.running,
      rec: RecState.recording,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SessionBottomControls(
            state: running,
            onTimerTap: () {},
            onRecToggle: () {},
            onStreamToggle: () {},
          ),
        ),
      ),
    );
    expect(find.text('Pause timer'), findsOneWidget);
    expect(find.text('Pause recording'), findsOneWidget);
    expect(find.text('Pause'), findsNothing);
    for (final label in ['TIMER', 'RECORDING', 'STREAMING', '00:00']) {
      final text = tester.widget<Text>(find.text(label));
      expect(text.style!.fontSize, greaterThanOrEqualTo(12));
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SessionBottomControls(
            state: running.copyWith(
              timer: MatchTimer.paused,
              rec: RecState.paused,
            ),
            onTimerTap: () {},
            onRecToggle: () {},
            onStreamToggle: () {},
          ),
        ),
      ),
    );
    expect(find.text('Resume timer'), findsOneWidget);
    expect(find.text('Resume recording'), findsOneWidget);
  });

  testWidgets('end confirmation explains checked stops without changing them', (
    tester,
  ) async {
    (bool?, bool?)? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => result = await showSessionEndPrompt(
                context,
                askStopRec: true,
                askStopStream: true,
              ),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Checked options stop recording and streaming'),
      findsOneWidget,
    );
    await tester.tap(find.text('End match').last);
    await tester.pumpAndSettle();
    expect(result, (true, true));
  });
}
