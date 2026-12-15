import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/app/app.dart';
import 'package:little_explorers/app/session/app_session_cubit.dart';
import 'package:little_explorers/core/database/app_database.dart';
import 'package:little_explorers/features/games/swipe_sort/swipe_sort_page.dart';
import 'package:little_explorers/features/games/swipe_sort/swipe_sort_round.dart';
import 'package:little_explorers/features/learning/data/progress_repository.dart';
import 'package:little_explorers/features/offline/content_packs.dart';
import 'package:little_explorers/features/profile/data/profile_repository.dart';
import 'package:little_explorers/features/profile/domain/profile.dart';
import 'package:little_explorers/features/sync/sync_repository.dart';

import 'helpers.dart';

void main() {
  group('SwipeSortRound', () {
    test('a round is eight cards: half yes, two sums, never three alike in a row', () {
      for (var seed = 0; seed < 60; seed++) {
        final round = SwipeSortRound(random: math.Random(seed));
        final cards = round.cards;
        expect(cards, hasLength(8));
        expect(cards.where((c) => c.yes), hasLength(4));
        expect(cards.whereType<SumCard>(), hasLength(2));
        for (var i = 2; i < cards.length; i++) {
          final same = cards[i].yes == cards[i - 1].yes && cards[i - 1].yes == cards[i - 2].yes;
          expect(same, isFalse, reason: 'seed $seed, card $i');
        }
        final emoji = cards.whereType<PictureCard>().map((c) => c.emoji).toList();
        expect(emoji.toSet(), hasLength(emoji.length), reason: 'no picture twice in a round');
      }
    });

    test('every card is answered by its deck, and wrong sums are near misses', () {
      for (var seed = 0; seed < 60; seed++) {
        for (final card in SwipeSortRound(random: math.Random(seed)).cards) {
          switch (card) {
            case PictureCard(:final question, :final emoji, :final yes):
              final deck = SwipeDeck.pictures[question]!;
              expect((yes ? deck.yes : deck.no), contains(emoji));
            case SumCard(:final a, :final b, :final shown, :final yes):
              expect(a + b, lessThanOrEqualTo(10));
              expect(shown, greaterThanOrEqualTo(0));
              expect((shown - (a + b)).abs(), yes ? 0 : inInclusiveRange(1, 2));
          }
        }
      }
    });

    test('no picture is both a yes and a no for the same question', () {
      for (final MapEntry(:key, :value) in SwipeDeck.pictures.entries) {
        expect(value.yes.toSet().intersection(value.no.toSet()), isEmpty, reason: key.name);
      }
    });

    test('each card is answered once; only right answers count', () {
      final round = SwipeSortRound(random: math.Random(4));
      expect(round.answer(yes: !round.card.yes), isFalse);
      while (!round.finished) {
        expect(round.answer(yes: round.card.yes), isTrue);
      }
      expect(round.right, 7);
      expect(() => round.answer(yes: true), throwsStateError);
    });
  });

  group('Swipe Sort game', () {
    late AppDatabase db;

    setUp(() => db = memoryDatabase());
    tearDown(() => db.close());

    Future<void> frames(WidgetTester tester, [int n = 10]) async {
      for (var i = 0; i < n; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> pumpApp(WidgetTester tester, AppLanguage language) async {
      await ProfileRepository(db).createProfile(ageBand: AgeBand.fiveToSix, language: language);
      tester.view.physicalSize = const Size(1170, 2532);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        LittleExplorersApp(
          deps: AppDependencies(
            profiles: ProfileRepository(db),
            content: FakeContentRepository(testContent),
            progress: ProgressRepository(db),
            sync: const DisabledSyncRepository(),
            packStore: PackStore(Directory.systemTemp.createTempSync('packs')),
            useGoogleFonts: false,
          ),
        ),
      );
      await frames(tester);
    }

    final card = find.byKey(const ValueKey('swipe-card'));

    /// The right answer for the card on screen, worked out from what it shows.
    bool rightAnswer(WidgetTester tester, Map<String, SwipeQuestion> questions) {
      final label = tester.getSemantics(card).label;
      final shown = label
          .substring(label.indexOf(':') + 1)
          .trim()
          .replaceAllMapped(RegExp('[۰-۹]'), (m) => '${m[0]!.codeUnitAt(0) - 0x06F0}');
      final sum = RegExp(r'^(\d+) \+ (\d+) = (\d+)$').firstMatch(shown);
      if (sum != null) {
        return int.parse(sum[1]!) + int.parse(sum[2]!) == int.parse(sum[3]!);
      }
      final question = questions.entries.firstWhere((e) => find.text(e.key).evaluate().isNotEmpty).value;
      return SwipeDeck.pictures[question]!.yes.contains(shown);
    }

    const english = {
      'Is it a fruit?': SwipeQuestion.fruit,
      'Is it an animal?': SwipeQuestion.animal,
      'Is it yellow?': SwipeQuestion.yellow,
      'Can it fly?': SwipeQuestion.flies,
    };

    testWidgets('buttons with still cards: a round ends, saves stars and goes back to the map', (tester) async {
      await pumpApp(tester, AppLanguage.enUS);
      final session = tester.element(find.byType(Scaffold).first).read<AppSessionCubit>();
      await tester.runAsync(() => session.updateSettings(session.state.settings.copyWith(reduceMotion: true)));
      await frames(tester);

      await tester.tap(find.bySemanticsLabel('Play: Swipe Sort'));
      await frames(tester);
      expect(find.byType(SwipeSortPage), findsOneWidget);

      // The first answer is wrong on purpose: Pip says what was right.
      final firstYes = rightAnswer(tester, english);
      await tester.tap(find.bySemanticsLabel(firstYes ? 'No' : 'Yes'));
      await frames(tester, 2);
      expect(find.textContaining('Oops!'), findsOneWidget);
      expect(find.bySemanticsLabel('1 of 8 cards'), findsOneWidget);
      await frames(tester, 40);

      for (var i = 1; i < 8; i++) {
        final yes = rightAnswer(tester, english);
        await tester.tap(find.bySemanticsLabel(yes ? 'Yes' : 'No'));
        await frames(tester, 2);
        expect(find.textContaining('Right!'), findsOneWidget, reason: 'card ${i + 1}');
        // Until the feedback has gone, so the next one stands alone.
        await frames(tester, 52);
      }

      await frames(tester, 20);
      expect(find.text('Well done, all finished!'), findsOneWidget);
      expect(find.text('7 of 8 right'), findsOneWidget);
      expect(find.bySemanticsLabel('2 stars'), findsOneWidget);

      final summary = await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return ProgressRepository(db).summary();
      });
      expect(summary!.completedActivityIds, contains(SwipeSortPage.activityId));
      expect(summary.totalStars, 2);

      await tester.tap(find.text('Back to map'));
      await frames(tester);
      expect(find.text('Alphabet Forest'), findsOneWidget);
    });

    testWidgets('swiping: a short drag springs back, a long one answers; eight right gives three stars', (
      tester,
    ) async {
      await pumpApp(tester, AppLanguage.enUS);
      await tester.tap(find.bySemanticsLabel('Play: Swipe Sort'));
      await frames(tester);

      final rest = tester.getCenter(card);
      await tester.drag(card, const Offset(40, 0));
      await frames(tester, 10);
      expect(tester.getCenter(card).dx, closeTo(rest.dx, 1));
      expect(find.bySemanticsLabel('0 of 8 cards'), findsOneWidget);

      for (var i = 0; i < 8; i++) {
        final yes = rightAnswer(tester, english);
        // "Yes" is on the right in English.
        await tester.drag(card, Offset(yes ? 220 : -220, 0));
        await frames(tester, 2);
        expect(find.textContaining('Right!'), findsOneWidget, reason: 'card ${i + 1}');
        // Until the feedback has gone, so the next one stands alone.
        await frames(tester, 52);
      }
      await frames(tester, 20);
      expect(find.text('8 of 8 right'), findsOneWidget);
      expect(find.bySemanticsLabel('3 stars'), findsOneWidget);

      await tester.tap(find.text('Play again'));
      await frames(tester);
      expect(find.bySemanticsLabel('0 of 8 cards'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Close'));
      await frames(tester);
      expect(find.text('Alphabet Forest'), findsOneWidget);
    });

    testWidgets('with still cards one swipe answers one card, even swiped again at once', (tester) async {
      await pumpApp(tester, AppLanguage.enUS);
      final session = tester.element(find.byType(Scaffold).first).read<AppSessionCubit>();
      await tester.runAsync(() => session.updateSettings(session.state.settings.copyWith(reduceMotion: true)));
      await frames(tester);
      await tester.tap(find.bySemanticsLabel('Play: Swipe Sort'));
      await frames(tester);

      final first = tester.getSemantics(card).label;
      await tester.drag(card, const Offset(-220, 0));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.drag(card, const Offset(-220, 0));
      await tester.tap(find.bySemanticsLabel('Yes'));
      await frames(tester, 10);
      expect(find.bySemanticsLabel('1 of 8 cards'), findsOneWidget);
      expect(tester.getSemantics(card).label, isNot(first));
      await frames(tester, 40);
    });

    testWidgets('in Urdu "yes" is on the left, and a swipe towards it means yes', (tester) async {
      await pumpApp(tester, AppLanguage.urPK);
      await tester.tap(find.bySemanticsLabel(RegExp('ہاں یا نہ')));
      await frames(tester);

      expect(
        tester.getCenter(find.bySemanticsLabel('ہاں')).dx,
        lessThan(tester.getCenter(find.bySemanticsLabel('نہ')).dx),
      );
      const urdu = {
        'کیا یہ پھل ہے؟': SwipeQuestion.fruit,
        'کیا یہ جانور ہے؟': SwipeQuestion.animal,
        'کیا یہ پیلا ہے؟': SwipeQuestion.yellow,
        'کیا یہ اڑ سکتا ہے؟': SwipeQuestion.flies,
      };
      for (var i = 0; i < 3; i++) {
        final yes = rightAnswer(tester, urdu);
        await tester.drag(card, Offset(yes ? -220 : 220, 0));
        await frames(tester, 2);
        expect(find.textContaining('شاباش!'), findsOneWidget, reason: 'card ${i + 1}');
        // Until the feedback has gone, so the next one stands alone.
        await frames(tester, 52);
      }
    });
  });
}
