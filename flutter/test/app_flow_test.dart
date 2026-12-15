import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/app/app.dart';
import 'package:little_explorers/app/session/app_session_cubit.dart';
import 'package:little_explorers/core/database/app_database.dart';
import 'package:little_explorers/features/learning/data/progress_repository.dart';
import 'package:little_explorers/features/offline/content_packs.dart';
import 'package:little_explorers/features/profile/data/profile_repository.dart';
import 'package:little_explorers/features/profile/domain/profile.dart';
import 'package:little_explorers/features/sync/sync_repository.dart';

import 'helpers.dart';

void main() {
  late AppDatabase db;

  setUp(() => db = memoryDatabase());
  tearDown(() => db.close());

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
    // Mascot animations loop forever, so pump fixed frames instead of settling.
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('first launch goes to welcome, and setup sits behind the parent gate', (tester) async {
    await pumpApp(tester);
    expect(find.text("I'm a grown-up"), findsOneWidget);

    await tester.tap(find.text("I'm a grown-up"));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Grown-ups only'), findsOneWidget);
    expect(find.text('Tap these numbers in order'), findsOneWidget);
  });

  testWidgets('a German or Urdu phone still starts in English before setup', (tester) async {
    tester.platformDispatcher.localesTestValue = const [Locale('de', 'DE')];
    addTearDown(tester.platformDispatcher.clearLocalesTestValue);
    await pumpApp(tester);
    expect(find.text("I'm a grown-up"), findsOneWidget);

    expect(AppLanguage.fromDevice(const Locale('de', 'DE')), AppLanguage.enUS);
    expect(AppLanguage.fromDevice(const Locale('ur', 'PK')), AppLanguage.enUS);
    expect(AppLanguage.fromDevice(const Locale('en', 'GB')), AppLanguage.enGB);
  });

  testWidgets('a grown-up can switch the learning language later', (tester) async {
    final repo = ProfileRepository(db);
    final child = await repo.createProfile(ageBand: AgeBand.fiveToSix, language: AppLanguage.enUS);
    await pumpApp(tester);
    expect(find.text('Alphabet Forest'), findsOneWidget);

    final session = tester.element(find.byType(Scaffold).first).read<AppSessionCubit>();
    // The database write runs on real time, outside the test's fake clock.
    await tester.runAsync(() => session.updateProfile(child.copyWith(language: AppLanguage.deDE)));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Alphabet Forest'), findsNothing);
    expect(find.text('Buchstabenwald'), findsOneWidget);
  });

  testWidgets('returning child lands on the map with the up-next activity', (tester) async {
    await ProfileRepository(db).createProfile(ageBand: AgeBand.fiveToSix, language: AppLanguage.enUS);
    await pumpApp(tester);

    expect(find.text('Alphabet Forest'), findsOneWidget);
    expect(find.text('Letter Explorer'), findsOneWidget);
  });

  testWidgets('system Back on the parent dashboard locks it and returns to the map', (tester) async {
    await ProfileRepository(db).createProfile(ageBand: AgeBand.fiveToSix, language: AppLanguage.enUS);
    await pumpApp(tester);
    Future<void> frames() async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.tap(find.byIcon(Icons.lock_outline_rounded));
    await frames();

    // Solve the gate by reading the spelled-out numbers.
    const words = ['', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine'];
    final prompt = tester.widget<Text>(find.textContaining(' · ')).data!;
    for (final word in prompt.split(' · ')) {
      await tester.tap(find.text('${words.indexOf(word)}').last);
      await tester.pump(const Duration(milliseconds: 100));
    }
    await frames();
    expect(find.text("Explorer's progress"), findsOneWidget);

    // Android's Back button. Before the fix there was no page under the
    // dashboard, so this closed the app instead.
    await tester.binding.handlePopRoute();
    await frames();

    expect(find.text('Alphabet Forest'), findsOneWidget);
    expect(find.text("Explorer's progress"), findsNothing);
  });

  testWidgets('the name pill opens Settings behind the gate, and Back returns to the map locked', (tester) async {
    await ProfileRepository(db).createProfile(ageBand: AgeBand.fiveToSix, language: AppLanguage.enUS);
    await pumpApp(tester);
    Future<void> frames() async {
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> solveGate() async {
      const words = ['', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine'];
      final prompt = tester.widget<Text>(find.textContaining(' · ')).data!;
      for (final word in prompt.split(' · ')) {
        await tester.tap(find.text('${words.indexOf(word)}').last);
        await tester.pump(const Duration(milliseconds: 100));
      }
      await frames();
    }

    final pill = find.bySemanticsLabel(RegExp(r'Language and settings \(grown-ups only\)$'));
    expect(pill, findsOneWidget);
    await tester.tap(pill);
    await frames();
    await solveGate();
    expect(find.text('Learning language'), findsOneWidget);

    // The app-bar arrow and Android's Back both go straight to the map.
    await tester.tap(find.byTooltip('Kid mode'));
    await frames();
    expect(find.text('Alphabet Forest'), findsOneWidget);
    expect(find.text('Learning language'), findsNothing);
    final session = tester.element(find.byType(Scaffold).first).read<AppSessionCubit>();
    expect(session.isParentUnlocked, isFalse);

    await tester.tap(pill);
    await frames();
    await solveGate();
    await tester.binding.handlePopRoute();
    await frames();
    expect(find.text('Alphabet Forest'), findsOneWidget);
    expect(session.isParentUnlocked, isFalse);
  });
}
