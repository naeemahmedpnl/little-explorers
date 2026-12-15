import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/app/app.dart';
import 'package:little_explorers/app/session/app_session_cubit.dart';
import 'package:little_explorers/core/database/app_database.dart';
import 'package:little_explorers/features/games/feed_pip/feed_pip_page.dart';
import 'package:little_explorers/features/games/feed_pip/feed_pip_round.dart';
import 'package:little_explorers/features/learning/data/progress_repository.dart';
import 'package:little_explorers/features/offline/content_packs.dart';
import 'package:little_explorers/features/profile/data/profile_repository.dart';
import 'package:little_explorers/features/profile/domain/profile.dart';
import 'package:little_explorers/features/sync/sync_repository.dart';

import 'helpers.dart';

void main() {
  group('FeedPipRound', () {
    test('four asks for 2, 3, 4 and 5 of different foods; the tray always has enough', () {
      for (var seed = 0; seed < 40; seed++) {
        final round = FeedPipRound(random: math.Random(seed));
        expect(round.tasks.map((t) => t.count).toList()..sort(), [2, 3, 4, 5]);
        expect(round.tasks.map((t) => t.food).toSet(), hasLength(4));
        expect(round.total, 14);
        for (final t in round.tasks) {
          expect(t.tray, hasLength(6));
          final asked = t.tray.where((f) => f == t.food).length;
          // One spare where it fits, so the child has to stop at the number.
          expect(asked, t.count < 5 ? t.count + 1 : t.count);
          expect(t.tray.where((f) => f != t.food), isNotEmpty, reason: 'something else to choose');
        }
      }
    });

    test('right food is eaten and counted; wrong food is refused and costs a first try', () {
      final round = FeedPipRound(random: math.Random(1));
      final first = round.task;
      final wrong = first.tray.indexWhere((f) => f != first.food);
      expect(round.give(wrong), FeedOutcome.wrong);
      expect(first.fed, 0);

      final right = [
        for (var i = 0; i < first.tray.length; i++)
          if (first.tray[i] == first.food) i,
      ];
      for (var k = 0; k < first.count - 1; k++) {
        expect(round.give(right[k]), FeedOutcome.ate);
      }
      expect(round.give(right[0]), FeedOutcome.ignored, reason: 'already eaten');
      expect(round.give(right[first.count - 1]), FeedOutcome.taskDone);
      expect(round.index, 1);
      expect(round.task, isNot(same(first)));

      while (!round.finished) {
        final t = round.task;
        final slot = [for (var i = 0; i < t.tray.length; i++) i].firstWhere(
          (i) => t.tray[i] == t.food && !t.eaten.contains(i),
        );
        round.give(slot);
      }
      expect(round.fed, 14);
      expect(round.correctFirstTry, 13);
      expect(round.give(0), FeedOutcome.ignored);
    });
  });

  group('Feed Pip game', () {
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
      await tester.tap(find.bySemanticsLabel('Play: Feed Pip'));
      await frames(tester);
    }

    const singular = {
      'apples': 'apple',
      'bananas': 'banana',
      'strawberries': 'strawberry',
      'carrots': 'carrot',
      'cookies': 'cookie',
    };

    /// The ask on screen: how many, and which food (as the tray names it).
    (int, String) ask(WidgetTester tester) {
      final text = tester.widget<Text>(find.textContaining(RegExp(r'^Give Pip \d+ \w+!$'))).data!;
      final m = RegExp(r'^Give Pip (\d+) (\w+)!$').firstMatch(text)!;
      return (int.parse(m[1]!), singular[m[2]!]!);
    }

    /// Tray places still showing [food].
    List<Finder> onTray(WidgetTester tester, String food) {
      final all = find.bySemanticsLabel(food);
      return [for (var i = 0; i < all.evaluate().length; i++) all.at(i)];
    }

    testWidgets('tapping food with still motion: a round ends, saves stars and goes back to the map', (tester) async {
      await pumpApp(tester, still: true);
      expect(find.byType(FeedPipPage), findsOneWidget);
      expect(find.text("I'm hungry!"), findsOneWidget);

      // A wrong one first: refused, and nothing is eaten.
      final (_, firstFood) = ask(tester);
      final other = singular.values.firstWhere((f) => f != firstFood && onTray(tester, f).isNotEmpty);
      await tester.tap(onTray(tester, other).first);
      await frames(tester, 4);
      expect(find.text('Not that one!'), findsOneWidget);
      expect(find.bySemanticsLabel('0 of 14 eaten'), findsOneWidget);

      for (var a = 0; a < 4; a++) {
        final (count, food) = ask(tester);
        final spare = onTray(tester, food).length - count;
        expect(spare, count < 5 ? 1 : 0, reason: 'ask ${a + 1}');
        for (var k = 1; k <= count; k++) {
          await tester.tap(onTray(tester, food).first);
          await frames(tester, 2);
          expect(find.text(k < count ? '$k!' : '$k! Yum!'), findsOneWidget);
          await frames(tester, 4);
        }
        // The spare one is left over, and the next ask comes up.
        await frames(tester, 30);
      }

      expect(find.text('Well done, all finished!'), findsOneWidget);
      expect(find.text('Pip ate 14 snacks'), findsOneWidget);
      expect(find.bySemanticsLabel('3 stars'), findsOneWidget); // 13 of 14 right first time

      final summary = await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return ProgressRepository(db).summary();
      });
      expect(summary!.completedActivityIds, contains(FeedPipPage.activityId));

      await tester.tap(find.text('Back to map'));
      await frames(tester);
      expect(find.text('Alphabet Forest'), findsOneWidget);
    });

    testWidgets('food dragged onto Pip is eaten; dropped elsewhere it goes back', (tester) async {
      await pumpApp(tester);
      final (_, food) = ask(tester);
      final pip = find.byKey(const ValueKey('pip-mouth'));

      // Dropped on the cloud above the tray: nothing happens.
      final tile = onTray(tester, food).first;
      await tester.drag(tile, const Offset(0, -60));
      await frames(tester, 10);
      expect(find.bySemanticsLabel('0 of 14 eaten'), findsOneWidget);

      final from = tester.getCenter(onTray(tester, food).first);
      final gesture = await tester.startGesture(from);
      await frames(tester, 2);
      await gesture.moveTo(tester.getCenter(pip));
      await frames(tester, 2);
      await gesture.up();
      await frames(tester, 6);
      expect(find.text('1!'), findsOneWidget);
      expect(find.bySemanticsLabel('1 of 14 eaten'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Close'));
      await frames(tester);
      expect(find.text('Alphabet Forest'), findsOneWidget);
    });
  });
}
