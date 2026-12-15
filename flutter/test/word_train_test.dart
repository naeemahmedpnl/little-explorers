import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/app/app.dart';
import 'package:little_explorers/app/session/app_session_cubit.dart';
import 'package:little_explorers/core/database/app_database.dart';
import 'package:little_explorers/features/games/bubble_pop/bubble_pop_round.dart';
import 'package:little_explorers/features/games/word_train/word_train_page.dart';
import 'package:little_explorers/features/games/word_train/word_train_round.dart';
import 'package:little_explorers/features/learning/data/progress_repository.dart';
import 'package:little_explorers/features/offline/content_packs.dart';
import 'package:little_explorers/features/profile/data/profile_repository.dart';
import 'package:little_explorers/features/profile/domain/profile.dart';
import 'package:little_explorers/features/sync/sync_repository.dart';

import 'helpers.dart';

void main() {
  group('WordTrainRound', () {
    for (final lang in ['en', 'de', 'ur']) {
      test('$lang: five different words; every tray has the letter and three that look different', () {
        for (var seed = 0; seed < 30; seed++) {
          final round = WordTrainRound(languageCode: lang, random: math.Random(seed));
          expect(round.words, hasLength(5));
          expect(round.words.map((w) => w.written).toSet(), hasLength(5));
          expect(round.total, round.words.fold<int>(0, (n, w) => n + w.letters.length));
          while (!round.finished) {
            final word = round.word;
            final tray = round.tray;
            expect(tray, hasLength(4));
            expect(tray.toSet(), hasLength(4));
            expect(tray, contains(round.needed));
            for (final other in tray.where((l) => l != round.needed)) {
              expect(word.letters, isNot(contains(other)), reason: '${word.written}: $other is in the word');
              for (final l in word.letters) {
                expect(BubbleAlphabet.distractorsFor(l, lang), contains(other), reason: '$other looks like $l');
              }
            }
            round.pick(tray.indexOf(round.needed));
          }
        }
      });
    }

    test('words are at most four letters, so a train fits on a phone', () {
      for (final lang in ['en', 'de', 'ur']) {
        for (final w in WordDeck.wordsFor(lang)) {
          expect(w.letters.length, inInclusiveRange(2, 4), reason: w.written);
        }
      }
    });

    test('letters load in order; wrong ones are refused and cost that wagon once', () {
      final round = WordTrainRound(languageCode: 'en', random: math.Random(3));
      final first = round.word;
      int wrong() => round.tray.indexWhere((l) => l != round.needed);
      int right() => round.tray.indexOf(round.needed);

      expect(round.pick(wrong()), TrainPick.wrong);
      expect(round.pick(wrong()), TrainPick.wrong);
      expect(round.loaded, 0);
      expect(round.mistakes, 2);

      for (var i = 0; i < first.letters.length - 1; i++) {
        expect(round.pick(right()), TrainPick.placed);
      }
      expect(round.pick(right()), TrainPick.wordDone);
      expect(round.index, 1);
      expect(round.placed, first.letters.length);

      while (!round.finished) {
        round.pick(right());
      }
      expect(round.placed, round.total);
      expect(round.correctFirstTry, round.total - 1, reason: 'two wrong tries on one wagon count once');
      expect(round.pick(0), TrainPick.ignored);
    });
  });

  group('Word Train game', () {
    late AppDatabase db;

    setUp(() => db = memoryDatabase());
    tearDown(() => db.close());

    Future<void> frames(WidgetTester tester, [int n = 10]) async {
      for (var i = 0; i < n; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    Future<void> pumpApp(WidgetTester tester, {bool still = false}) async {
      await ProfileRepository(db).createProfile(ageBand: AgeBand.fiveToSix, language: AppLanguage.enUS);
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
      if (still) {
        final session = tester.element(find.byType(Scaffold).first).read<AppSessionCubit>();
        await tester.runAsync(() => session.updateSettings(session.state.settings.copyWith(reduceMotion: true)));
        await frames(tester);
      }
      // The games row scrolls; Word Train is past the edge.
      final play = find.bySemanticsLabel('Play: Word Train');
      await tester.ensureVisible(play);
      await frames(tester, 4);
      await tester.tap(play);
      await frames(tester);
    }

    /// The word asked for, split into wagons.
    List<String> asked(WidgetTester tester) {
      final text = tester.widget<Text>(find.textContaining(RegExp(r'^Spell [A-Z]+!$'))).data!;
      return RegExp(r'^Spell ([A-Z]+)!$').firstMatch(text)![1]!.split('');
    }

    /// Tray tiles, by the letter on them.
    Map<String, Finder> tray(WidgetTester tester) => {
      for (final e
          in find
              .byWidgetPredicate(
                (w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('letter-'),
              )
              .evaluate())
        (e.widget.key! as ValueKey<String>).value.split('-').last: find.byKey(e.widget.key!),
    };

    testWidgets('tapping letters with still motion: five words, stars saved, back to the map', (tester) async {
      await pumpApp(tester, still: true);
      expect(find.byType(WordTrainPage), findsOneWidget);
      expect(find.bySemanticsLabel('0 of 5 words'), findsOneWidget);

      // A wrong letter first: refused, and the train stays empty.
      final first = asked(tester);
      final wrong = tray(tester).entries.firstWhere((e) => e.key != first.first).value;
      await tester.tap(wrong);
      await frames(tester, 4);
      expect(find.text('Try another letter!'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^0 of \d letters on the train$')), findsOneWidget);

      for (var w = 0; w < 5; w++) {
        final word = asked(tester);
        for (var i = 0; i < word.length; i++) {
          final tiles = tray(tester);
          expect(tiles, hasLength(4));
          await tester.tap(tiles[word[i]]!);
          await frames(tester, 2);
          expect(find.bySemanticsLabel('${i + 1} of ${word.length} letters on the train'), findsOneWidget);
        }
        expect(find.text('${word.join()}! Choo choo!'), findsOneWidget);
        await frames(tester, 34);
      }

      expect(find.text('Well done, all finished!'), findsOneWidget);
      expect(find.text('You spelled 5 words'), findsOneWidget);
      expect(find.bySemanticsLabel('3 stars'), findsOneWidget); // one wagon missed

      final summary = await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return ProgressRepository(db).summary();
      });
      expect(summary!.completedActivityIds, contains(WordTrainPage.activityId));

      await tester.tap(find.text('Back to map'));
      await frames(tester);
      expect(find.text('Alphabet Forest'), findsOneWidget);
    });

    testWidgets('a letter dragged onto the train loads; a full train drives off and the next one comes', (
      tester,
    ) async {
      await pumpApp(tester);
      final word = asked(tester);
      final train = find.byKey(const ValueKey('train'));

      final gesture = await tester.startGesture(tester.getCenter(tray(tester)[word.first]!));
      await frames(tester, 2);
      await gesture.moveTo(tester.getCenter(train));
      await frames(tester, 2);
      await gesture.up();
      await frames(tester, 4);
      expect(find.bySemanticsLabel('1 of ${word.length} letters on the train'), findsOneWidget);

      for (final l in word.skip(1)) {
        await tester.tap(tray(tester)[l]!);
        await frames(tester, 2);
      }
      // Toot, drive away, drive in.
      await frames(tester, 60);
      expect(find.bySemanticsLabel('1 of 5 words'), findsOneWidget);
      expect(asked(tester).join(), isNot(word.join()));
      expect(find.bySemanticsLabel(RegExp(r'^0 of \d letters on the train$')), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Close'));
      await frames(tester);
      expect(find.text('Alphabet Forest'), findsOneWidget);
    });
  });
}
