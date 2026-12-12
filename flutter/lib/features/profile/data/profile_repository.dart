import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../domain/profile.dart';

/// Local-first storage for the child profile and parent settings.
class ProfileRepository {
  ProfileRepository(this._db, {DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final AppDatabase _db;
  static const _uuid = Uuid();
  final DateTime Function() _clock;

  Future<ChildProfile?> currentProfile() async {
    final row = await (_db.select(_db.childProfiles)..limit(1)).getSingleOrNull();
    return row == null ? null : _toProfile(row);
  }

  Future<ChildProfile> createProfile({
    required AgeBand ageBand,
    required AppLanguage language,
    String? nickname,
  }) async {
    final trimmed = nickname?.trim();
    final profile = ChildProfile(
      id: _uuid.v4(),
      nickname: (trimmed == null || trimmed.isEmpty) ? null : trimmed,
      ageBand: ageBand,
      language: language,
      createdAt: _clock(),
    );
    await _db
        .into(_db.childProfiles)
        .insert(
          ChildProfilesCompanion.insert(
            id: profile.id,
            nickname: Value(profile.nickname),
            ageBand: profile.ageBand.code,
            localeTag: profile.language.tag,
            createdAt: profile.createdAt,
          ),
        );
    return profile;
  }

  Future<void> updateProfile(ChildProfile profile) async {
    await (_db.update(_db.childProfiles)..where((t) => t.id.equals(profile.id))).write(
      ChildProfilesCompanion(
        nickname: Value(profile.nickname),
        ageBand: Value(profile.ageBand.code),
        localeTag: Value(profile.language.tag),
      ),
    );
  }

  /// Links the local profile to its backend row (cloud backup).
  Future<void> setRemoteId(String profileId, String? remoteId) async {
    await (_db.update(_db.childProfiles)..where((t) => t.id.equals(profileId))).write(
      ChildProfilesCompanion(remoteId: Value(remoteId)),
    );
  }

  Future<AppSettings> settings() async {
    final row = await (_db.select(_db.parentSettings)..where((t) => t.id.equals(1))).getSingleOrNull();
    if (row == null) return const AppSettings();
    return AppSettings(
      soundOn: row.soundOn,
      voiceOn: row.voiceOn,
      reduceMotion: row.reduceMotion,
      breakReminder: row.breakReminder,
      cloudBackup: row.cloudBackup,
      crashReports: row.crashReports,
    );
  }

  Future<void> saveSettings(AppSettings s) async {
    await _db
        .into(_db.parentSettings)
        .insertOnConflictUpdate(
          ParentSettingsCompanion.insert(
            id: const Value(1),
            soundOn: Value(s.soundOn),
            voiceOn: Value(s.voiceOn),
            reduceMotion: Value(s.reduceMotion),
            breakReminder: Value(s.breakReminder),
            cloudBackup: Value(s.cloudBackup),
            crashReports: Value(s.crashReports),
          ),
        );
  }

  /// Removes the profile and every attempt on this device.
  Future<void> deleteAllLearningData() => _db.wipeLearningData();

  ChildProfile _toProfile(ChildProfileRow row) => ChildProfile(
    id: row.id,
    nickname: row.nickname,
    ageBand: AgeBand.fromCode(row.ageBand),
    language: AppLanguage.fromTag(row.localeTag),
    createdAt: row.createdAt,
    remoteId: row.remoteId,
  );
}
