import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'app_database.g.dart';

/// The single child profile on this device. No real names, no birth dates.
@DataClassName('ChildProfileRow')
class ChildProfiles extends Table {
  TextColumn get id => text()();
  TextColumn get nickname => text().nullable().withLength(min: 1, max: 16)();
  TextColumn get ageBand => text()();
  TextColumn get localeTag => text()();
  DateTimeColumn get createdAt => dateTime()();

  /// The profile's id on the backend, set once a parent turns on cloud backup.
  TextColumn get remoteId => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// One finished activity. `clientAttemptId` makes cloud sync idempotent.
@DataClassName('AttemptRow')
class ActivityAttempts extends Table {
  TextColumn get clientAttemptId => text()();
  TextColumn get profileId => text().references(ChildProfiles, #id, onDelete: KeyAction.cascade)();
  TextColumn get activityId => text()();
  TextColumn get worldId => text()();
  TextColumn get skill => text()();
  IntColumn get correctCount => integer()();
  IntColumn get totalCount => integer()();
  IntColumn get hintsUsed => integer().withDefault(const Constant(0))();
  IntColumn get stars => integer()();
  DateTimeColumn get completedAt => dateTime()();
  BoolColumn get synced => boolean().withDefault(const Constant(false))();

  @override
  Set<Column<Object>> get primaryKey => {clientAttemptId};
}

/// Parent-controlled settings (single row, id = 1).
@DataClassName('ParentSettingsRow')
class ParentSettings extends Table {
  IntColumn get id => integer().withDefault(const Constant(1))();
  BoolColumn get soundOn => boolean().withDefault(const Constant(true))();
  BoolColumn get voiceOn => boolean().withDefault(const Constant(true))();
  BoolColumn get reduceMotion => boolean().withDefault(const Constant(false))();
  BoolColumn get breakReminder => boolean().withDefault(const Constant(true))();
  BoolColumn get cloudBackup => boolean().withDefault(const Constant(false))();
  BoolColumn get crashReports => boolean().withDefault(const Constant(true))();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

@DriftDatabase(tables: [ChildProfiles, ActivityAttempts, ParentSettings])
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(driftDatabase(name: 'little_explorers'));

  /// For tests: pass `NativeDatabase.memory()`.
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await into(parentSettings).insert(ParentSettingsCompanion.insert());
    },
    onUpgrade: (m, from, to) async {
      if (from < 2) await m.addColumn(childProfiles, childProfiles.remoteId);
    },
    beforeOpen: (details) async {
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );

  /// Privacy center → "Delete all learning data".
  Future<void> wipeLearningData() => transaction(() async {
    await delete(activityAttempts).go();
    await delete(childProfiles).go();
    await update(parentSettings).write(
      const ParentSettingsCompanion(cloudBackup: Value(false)),
    );
  });
}
