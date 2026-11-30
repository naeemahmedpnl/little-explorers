import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:little_explorers/app/app.dart';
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
}
