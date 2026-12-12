import 'dart:ui';

import 'package:equatable/equatable.dart';

/// Parent-selected age band. We never ask for a birth date (PRD §8.2).
enum AgeBand {
  fourToFive('4-5', '4–5'),
  fiveToSix('5-6', '5–6'),
  sixToSeven('6-7', '6–7'),
  sevenToEight('7-8', '7–8');

  const AgeBand(this.code, this.label);

  /// Stored value; matches the `age_band` enum in Postgres.
  final String code;
  final String label;

  static AgeBand fromCode(String code) => values.firstWhere((b) => b.code == code, orElse: () => fiveToSix);
}

/// Supported learning languages. `tag` matches the `locale_code` enum and the
/// `assets/learning_content/<tag>/` folder.
enum AppLanguage {
  enUS(Locale('en', 'US'), 'en-US', 'EN-US', 'English', 'American'),
  enGB(Locale('en', 'GB'), 'en-GB', 'EN-GB', 'English', 'British'),
  deDE(Locale('de', 'DE'), 'de-DE', 'DE', 'Deutsch', 'German'),
  urPK(Locale('ur', 'PK'), 'ur-PK', 'UR', 'اردو', 'Urdu');

  const AppLanguage(this.locale, this.tag, this.badge, this.nativeName, this.englishName);

  final Locale locale;
  final String tag;
  final String badge;
  final String nativeName;
  final String englishName;

  bool get isRtl => this == urPK;

  static AppLanguage fromTag(String tag) => values.firstWhere((l) => l.tag == tag, orElse: () => enUS);

  /// Best match for the device locale on first launch.
  static AppLanguage fromDevice(Locale device) {
    for (final l in values) {
      if (l.locale.languageCode == device.languageCode && l.locale.countryCode == device.countryCode) return l;
    }
    return switch (device.languageCode) {
      'de' => deDE,
      'ur' => urPK,
      'en' when device.countryCode == 'GB' => enGB,
      _ => enUS,
    };
  }
}

class ChildProfile extends Equatable {
  const ChildProfile({
    required this.id,
    required this.ageBand,
    required this.language,
    required this.createdAt,
    this.nickname,
    this.remoteId,
  });

  final String id;

  /// Backend id once cloud backup is on; null while the profile is device-only.
  final String? remoteId;
  final String? nickname;
  final AgeBand ageBand;
  final AppLanguage language;
  final DateTime createdAt;

  ChildProfile copyWith({String? nickname, AgeBand? ageBand, AppLanguage? language, String? remoteId}) =>
      ChildProfile(
        id: id,
        nickname: nickname ?? this.nickname,
        ageBand: ageBand ?? this.ageBand,
        language: language ?? this.language,
        createdAt: createdAt,
        remoteId: remoteId ?? this.remoteId,
      );

  @override
  List<Object?> get props => [id, nickname, ageBand, language, createdAt, remoteId];
}

class AppSettings extends Equatable {
  const AppSettings({
    this.soundOn = true,
    this.voiceOn = true,
    this.reduceMotion = false,
    this.breakReminder = true,
    this.cloudBackup = false,
    this.crashReports = true,
  });

  final bool soundOn;
  final bool voiceOn;
  final bool reduceMotion;
  final bool breakReminder;
  final bool cloudBackup;
  final bool crashReports;

  AppSettings copyWith({
    bool? soundOn,
    bool? voiceOn,
    bool? reduceMotion,
    bool? breakReminder,
    bool? cloudBackup,
    bool? crashReports,
  }) => AppSettings(
    soundOn: soundOn ?? this.soundOn,
    voiceOn: voiceOn ?? this.voiceOn,
    reduceMotion: reduceMotion ?? this.reduceMotion,
    breakReminder: breakReminder ?? this.breakReminder,
    cloudBackup: cloudBackup ?? this.cloudBackup,
    crashReports: crashReports ?? this.crashReports,
  );

  @override
  List<Object?> get props => [soundOn, voiceOn, reduceMotion, breakReminder, cloudBackup, crashReports];
}
