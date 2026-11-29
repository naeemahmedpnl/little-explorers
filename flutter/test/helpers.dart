import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:little_explorers/core/database/app_database.dart';
import 'package:little_explorers/core/design_system/app_theme.dart';
import 'package:little_explorers/features/learning/data/content_repository.dart';
import 'package:little_explorers/features/learning/domain/learning_content.dart';
import 'package:little_explorers/l10n/l10n.dart';

AppDatabase memoryDatabase() =>
    AppDatabase.forTesting(DatabaseConnection(NativeDatabase.memory(), closeStreamsSynchronously: true));

/// Serves fixed content without touching the asset bundle.
class FakeContentRepository extends ContentRepository {
  FakeContentRepository(this.content);

  final LearningContent content;

  @override
  Future<LearningContent> load(String localeTag) async => content;
}

const letterActivity = Activity(
  id: 'alphabet_letters_001',
  worldId: 'alphabet_forest',
  moduleId: 'letter_explorer',
  skill: 'letter_recognition',
  type: ActivityType.chooseSymbol,
  difficulty: 1,
  title: 'Letter Explorer',
  questions: [
    Question(prompt: 'Find B', options: ['D', 'B', 'P'], answer: 'B', hint: 'two bumps', praise: 'B!'),
    Question(prompt: 'Find A', options: ['A', 'H', 'V'], answer: 'A', hint: 'a tent', praise: 'A!'),
  ],
);

const testContent = LearningContent(
  localeTag: 'en-US',
  worlds: [
    LearningWorld(
      id: 'alphabet_forest',
      published: true,
      modules: [
        LearningModule(
          id: 'letter_explorer',
          title: 'Letter Explorer',
          subtitle: 'Letters',
          activityIds: ['alphabet_letters_001'],
        ),
      ],
    ),
  ],
  activities: {'alphabet_letters_001': letterActivity},
);

/// Wraps a widget with theme and localizations, without network fonts.
Widget testApp(Widget child, {Locale locale = const Locale('en')}) => MaterialApp(
  locale: locale,
  supportedLocales: AppLocalizations.supportedLocales,
  localizationsDelegates: const [
    AppLocalizations.delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
  ],
  theme: AppTheme.build(locale, useGoogleFonts: false),
  home: Scaffold(body: child),
);
