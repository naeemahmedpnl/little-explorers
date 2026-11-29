import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/core/design_system/widgets/answer_tile.dart';
import 'package:little_explorers/core/design_system/widgets/clay.dart';
import 'package:little_explorers/core/utils/digits.dart';

import 'helpers.dart';

void main() {
  testWidgets('ClayButton calls back and is disabled without a handler', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      testApp(
        Column(
          children: [
            ClayButton(label: 'Go', onPressed: () => taps++),
            const ClayButton(label: 'Off', onPressed: null),
          ],
        ),
      ),
    );

    await tester.tap(find.text('Go'));
    await tester.tap(find.text('Off'));
    expect(taps, 1);
  });

  testWidgets('AnswerTile announces its state and ignores taps once wrong', (tester) async {
    var taps = 0;
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(testApp(AnswerTile(label: 'D', state: AnswerState.wrong, onTap: () => taps++)));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.bySemanticsLabel('D, not this one'), findsOneWidget);
    expect(find.byIcon(Icons.close_rounded), findsOneWidget, reason: 'state is not shown by colour alone');
    await tester.tap(find.text('D'));
    expect(taps, 0);
    handle.dispose();
  });

  testWidgets('touch targets meet the 48 dp guideline', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(testApp(ClayIconButton(icon: Icons.close, onPressed: () {}, semanticLabel: 'Close')));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    handle.dispose();
  });

  test('Urdu uses Eastern Arabic-Indic digits', () {
    expect(localizeDigits(205, const Locale('ur')), '۲۰۵');
    expect(localizeDigits(205, const Locale('de')), '205');
    expect(localizeDigitsIn('4–5', const Locale('ur')), '۴–۵');
    expect(localizeDigitsIn('4–5', const Locale('en')), '4–5');
  });
}
