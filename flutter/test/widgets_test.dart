import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/core/design_system/widgets/answer_tile.dart';
import 'package:little_explorers/core/design_system/widgets/clay.dart';
import 'package:little_explorers/core/utils/digits.dart';
import 'package:little_explorers/features/learning/domain/learning_content.dart';
import 'package:little_explorers/features/learning/presentation/picture_view.dart';
import 'package:little_explorers/features/learning/presentation/question_visuals.dart';

import 'helpers.dart';

void main() {
  group('counting pictures up to 20', _bigCountsTests);
  group('picture choice', _pictureTests);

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

void _bigCountsTests() {
  for (final (name, visual) in [
    ('20 to count', const CountVisual(CountableObject.star, 20)),
    ('9 + 9', const AddVisual(CountableObject.bird, 9, 9)),
    ('19 − 5', const SubtractVisual(CountableObject.apple, 19, 5)),
  ]) {
    testWidgets('$name fits inside a short picture card without clipping', (tester) async {
      // A small phone with the feedback sheet open leaves about this much room.
      await tester.pumpWidget(
        testApp(
          Center(
            child: SizedBox(
              width: 335,
              height: 170,
              child: Column(
                children: [Flexible(child: QuestionVisualView(visual: visual, revealAnswer: true))],
              ),
            ),
          ),
        ),
      );

      final card = tester.getRect(find.byType(QuestionVisualView));
      expect(card.height, lessThanOrEqualTo(170));
      final pictures = find.descendant(of: find.byType(QuestionVisualView), matching: find.byType(Icon));
      expect(pictures, findsWidgets);
      for (final element in pictures.evaluate()) {
        final rect = tester.getRect(find.byWidget(element.widget).first);
        expect(
          card.contains(rect.topLeft) && card.contains(rect.bottomRight - const Offset(.01, .01)),
          isTrue,
          reason: '$rect is outside the card $card',
        );
      }
    });
  }
}

void _pictureTests() {
  testWidgets('a long picture pattern shrinks to fit a small card and fills its "?" slot', (tester) async {
    const red = ColorPicture(Color(0xFFE5484D));
    const blue = ShapePicture(ShapeKind.star, Color(0xFF2F6FED));
    Future<void> pump() => tester.pumpWidget(
      testApp(
        const Center(
          child: SizedBox(
            width: 300,
            height: 160,
            child: Column(
              children: [
                Flexible(
                  child: QuestionVisualView(
                    visual: PicturesVisual([red, blue, red, blue, red, blue, red], answer: blue),
                    revealAnswer: false,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await pump();
    expect(tester.takeException(), isNull);
    expect(find.text('?'), findsOneWidget);
    final card = tester.getRect(find.byType(QuestionVisualView));
    for (final element in find.byType(PictureView).evaluate()) {
      final rect = tester.getRect(find.byWidget(element.widget).first);
      expect(rect.left >= card.left - .01 && rect.right <= card.right + .01, isTrue, reason: '$rect vs $card');
    }
  });

  testWidgets('a colour answer tile hides its word but still reads it out', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      testApp(
        Center(
          child: SizedBox(
            width: 160,
            child: AnswerTile(
              label: 'red',
              state: AnswerState.idle,
              onTap: () {},
              picture: const PictureView(ColorPicture(Color(0xFFE5484D)), size: 96),
              showCaption: false,
            ),
          ),
        ),
      ),
    );
    expect(find.text('red'), findsNothing);
    // The paint is drawn at full size, not collapsed to nothing.
    expect(
      tester.getSize(find.descendant(of: find.byType(PictureView), matching: find.byType(CustomPaint))),
      const Size(96, 96),
    );
    expect(find.bySemanticsLabel('red'), findsOneWidget);
    semantics.dispose();
  });
}
