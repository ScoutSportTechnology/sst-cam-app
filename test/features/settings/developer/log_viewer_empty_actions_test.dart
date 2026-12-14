import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sst_cam_app/core/services/log_service.dart';
import 'package:sst_cam_app/features/settings/developer/log_viewer_page.dart';

void main() {
  final log = LogService.instance;
  setUp(log.clear);
  tearDown(log.clear);

  testWidgets(
    'empty log disables copy and clear until a matching entry arrives',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: LogViewerPage(
            title: 'Camera',
            filter: (entry) => entry.source == 'Camera',
          ),
        ),
      );

      IconButton action(String tooltip) => tester.widget<IconButton>(
        find.byWidgetPredicate(
          (widget) => widget is IconButton && widget.tooltip == tooltip,
        ),
      );

      expect(action('Copy all').onPressed, isNull);
      expect(action('Clear all logs').onPressed, isNull);

      log.addEntry(level: 'INFO', source: 'App', message: 'unrelated');
      await tester.pump();
      expect(action('Copy all').onPressed, isNull);
      expect(action('Clear all logs').onPressed, isNull);

      log.addEntry(level: 'INFO', source: 'Camera', message: 'connected');
      await tester.pump();
      expect(action('Copy all').onPressed, isNotNull);
      expect(action('Clear all logs').onPressed, isNotNull);

      await tester.tap(find.byTooltip('Clear all logs'));
      await tester.pump();
      expect(log.entries, isEmpty);
      expect(action('Copy all').onPressed, isNull);
      expect(action('Clear all logs').onPressed, isNull);
    },
  );
}
