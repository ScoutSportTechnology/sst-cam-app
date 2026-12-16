import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sst_cam_app/core/theme/tokens.dart';
import 'package:sst_cam_app/core/widgets/wf_card.dart';

Iterable<Match> _undersizedFontSizes(String source) =>
    RegExp(
      r'fontSize:\s*(-?(?:0[xX][0-9a-fA-F]+|(?:\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?))',
    ).allMatches(source).where((match) {
      final value = match.group(1)!;
      return (int.tryParse(value) ?? double.parse(value)) < 12;
    });

void main() {
  test('font floor catches fractional sizes below 12', () {
    expect(
      _undersizedFontSizes(
        'fontSize: 11.5, fontSize: .5, fontSize: 1e1, fontSize: 8, '
        'fontSize: 12, fontSize: 12.5',
      ).length,
      4,
    );
  });

  test('app labels are at least 12 logical pixels', () {
    final undersized = <String>[];
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart') ||
          file.path == 'lib/core/models/overlay_layout.dart') {
        continue; // Firmware overlay typography is not an app UI label.
      }
      final source = file.readAsStringSync();
      for (final match in _undersizedFontSizes(source)) {
        undersized.add(
          '${file.path}:${'\n'.allMatches(source.substring(0, match.start)).length + 1}',
        );
      }
    }
    expect(
      undersized,
      isEmpty,
      reason: 'Labels smaller than 12px: $undersized',
    );
  });

  testWidgets('card control boundary is distinguishable against background', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: WfCard(child: Text('Control'))),
      ),
    );
    final card = tester.widget<Container>(
      find
          .ancestor(of: find.text('Control'), matching: find.byType(Container))
          .first,
    );
    final border = (card.decoration! as BoxDecoration).border! as Border;
    final stroke = Color.alphaBlend(border.top.color, T.surface);
    double luminance(Color color) => color.computeLuminance();
    final ratio = (luminance(stroke) + 0.05) / (luminance(T.bg) + 0.05);
    expect(ratio, greaterThanOrEqualTo(3));
  });
}
