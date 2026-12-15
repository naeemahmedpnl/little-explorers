import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/app/app.dart';
import 'package:little_explorers/app/session/app_session_cubit.dart';
import 'package:little_explorers/core/database/app_database.dart';
import 'package:little_explorers/features/games/bubble_pop/bubble_pop_page.dart';
import 'package:little_explorers/features/games/bubble_pop/bubble_pop_round.dart';
import 'package:little_explorers/features/learning/data/progress_repository.dart';
import 'package:little_explorers/features/offline/content_packs.dart';
import 'package:little_explorers/features/profile/data/profile_repository.dart';
import 'package:little_explorers/features/profile/domain/profile.dart';
import 'package:little_explorers/features/sync/sync_repository.dart';

import 'helpers.dart';

void main() {
  group('BubblePopRound', () {
    test('a round has three different letters with four bubbles each', () {
      final round = BubblePopRound(languageCode: 'en', random: math.Random(1));
      expect(round.targets, hasLength(3));
      expect(round.targets.toSet(), hasLength(3));
      expect(round.total, 12);

      for (var wave = 0; wave < 3; wave++) {
        final target = round.target;
        for (var i = 0; i < 3; i++) {
          expect(round.tap(target), BubbleTap.correct);
        }
        expect(round.tap(target), wave < 2 ? BubbleTap.waveDone : BubbleTap.finished);
      }
      expect(round.finished, isTrue);
      expect(round.found, 12);
      expect(round.tap('A'), BubbleTap.ignored);
    });

    test('wrong taps never end the round, they only lower the right-first-time count', () {
      final round = BubblePopRound(languageCode: 'en', random: math.Random(2));
      final wrong = BubbleAlphabet.distractorsFor(round.target, 'en').first;
      expect(round.tap(wrong), BubbleTap.wrong);
      expect(round.tap(wrong), BubbleTap.wrong);
      expect(round.finished, isFalse);
      expect(round.foundInWave, 0);
      expect(round.correctFirstTry, 10);
    });

    test('there are always at least two target bubbles in play', () {
      final round = BubblePopRound(languageCode: 'de', random: math.Random(3));
      for (var i = 0; i < 50; i++) {
        expect(round.nextLetter(targetsInPlay: 0), round.target);
        expect(round.nextLetter(targetsInPlay: 1), round.target);
      }
      final letters = {for (var i = 0; i < 200; i++) round.nextLetter(targetsInPlay: 2)};
      expect(letters.length, greaterThan(5), reason: 'other letters fill the rest');
    });

    test('Urdu never puts letters that differ only by dots side by side', () {
      for (var seed = 0; seed < 40; seed++) {
        final round = BubblePopRound(languageCode: 'ur', random: math.Random(seed));
        for (var i = 0; i < 30; i++) {
          final l = round.nextLetter(targetsInPlay: 2);
          if (round.target == 'ب') expect(['پ', 'ت', 'ٹ', 'ث'], isNot(contains(l)));
        }
        // The three letters of a round are never family-mates either.
        for (final t in round.targets) {
          final others = round.targets.where((o) => o != t);
          expect(others.every(BubbleAlphabet.distractorsFor(t, 'ur').contains), isTrue);
        }
      }
      expect(BubbleAlphabet.distractorsFor('ب', 'ur'), isNot(contains('ت')));
      expect(BubbleAlphabet.distractorsFor('ب', 'ur'), contains('م'));
    });
  });

  group('Bubble Pop game', () {
    late AppDatabase db;

    setUp(() => db = memoryDatabase());
    tearDown(() => db.close());

    /// Pumps [n] frames of 50 ms, the longest step the game takes per frame.
    Future<void> frames(WidgetTester tester, [int n = 10]) async {
      for (var i = 0; i < n; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> pumpApp(WidgetTester tester) async {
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

    String currentTarget(WidgetTester tester) {
      final prompt = tester.widget<Text>(find.textContaining(RegExp(r'^Pop the .+ bubbles!$'))).data!;
      return RegExp(r'^Pop the (.+) bubbles!$').firstMatch(prompt)!.group(1)!;
    }

    /// Bubbles with [letter] that a finger can hit: on screen, below the
    /// prompt card, and not already popping.
    List<Finder> bubblesOnScreen(WidgetTester tester, String letter) {
      final all = find.bySemanticsLabel('Bubble $letter');
      bool hittable(Finder f) {
        final c = tester.getCenter(f);
        if (c.dy < 200 || c.dy > 830) return false;
        final box = tester.renderObject(f);
        return tester.hitTestOnBinding(c).path.any((e) => e.target == box);
      }

      return [
        for (var i = 0; i < all.evaluate().length; i++)
          if (hittable(all.at(i))) all.at(i),
      ];
    }

    testWidgets('played from the map with still bubbles: a full round ends, saves stars and goes back', (
      tester,
    ) async {
      await ProfileRepository(db).createProfile(ageBand: AgeBand.fiveToSix, language: AppLanguage.enUS);
      await pumpApp(tester);
      final session = tester.element(find.byType(Scaffold).first).read<AppSessionCubit>();
      await tester.runAsync(() => session.updateSettings(session.state.settings.copyWith(reduceMotion: true)));
      await frames(tester);

      await tester.tap(find.bySemanticsLabel('Play: Bubble Pop'));
      await frames(tester);
      expect(find.byType(BubblePopPage), findsOneWidget);

      // One wrong tap: the bubble only shakes and nothing is lost.
      final wrongLetter = BubbleAlphabet.distractorsFor(currentTarget(tester), 'en').firstWhere(
        (l) => bubblesOnScreen(tester, l).isNotEmpty,
      );
      await tester.tap(bubblesOnScreen(tester, wrongLetter).first);
      await frames(tester);
      expect(find.text('Pop the ${currentTarget(tester)} bubbles!'), findsOneWidget);

      var pops = 0;
      while (find.text('Well done, all finished!').evaluate().isEmpty && pops < 20) {
        final targets = bubblesOnScreen(tester, currentTarget(tester));
        expect(targets, isNotEmpty, reason: 'a target bubble is always showing');
        await tester.tap(targets.first);
        pops++;
        // Long enough for the pop, and for the "next letter" pause between waves.
        await frames(tester, pops % 4 == 0 ? 44 : 12);
      }
      expect(pops, 12);
      expect(find.text('Well done, all finished!'), findsOneWidget);
      expect(find.text('You popped 12 bubbles'), findsOneWidget);
      expect(find.bySemanticsLabel('3 stars'), findsOneWidget); // 11 of 12 right first time

      final summary = await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return ProgressRepository(db).summary();
      });
      expect(summary!.completedActivityIds, contains(BubblePopPage.activityId));
      expect(summary.totalStars, 3);

      await tester.tap(find.text('Back to map'));
      await frames(tester);
      expect(find.text('Alphabet Forest'), findsOneWidget);
    });

    testWidgets('moving bubbles rise, and a target that reaches the screen can be popped', (tester) async {
      await ProfileRepository(db).createProfile(ageBand: AgeBand.fiveToSix, language: AppLanguage.enUS);
      await pumpApp(tester);
      await tester.tap(find.bySemanticsLabel('Play: Bubble Pop'));
      await frames(tester);

      final bubble = find.byKey(const ValueKey('bubble-0'));
      final before = tester.getCenter(bubble).dy;
      await frames(tester, 20);
      expect(tester.getCenter(bubble).dy, lessThan(before - 30));

      final target = currentTarget(tester);
      await tester.tap(bubblesOnScreen(tester, target).first);
      await frames(tester, 4);
      expect(find.bySemanticsLabel('1 of 12 found'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Close'));
      await frames(tester);
      expect(find.text('Alphabet Forest'), findsOneWidget);
    });
  });
}
