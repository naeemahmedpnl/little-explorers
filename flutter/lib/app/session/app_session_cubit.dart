import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../features/profile/data/profile_repository.dart';
import '../../features/profile/domain/profile.dart';

enum SessionStatus { loading, ready }

class AppSessionState extends Equatable {
  const AppSessionState({
    this.status = SessionStatus.loading,
    this.profile,
    this.settings = const AppSettings(),
    this.parentUnlockedUntil,
  });

  final SessionStatus status;
  final ChildProfile? profile;
  final AppSettings settings;

  /// The parent area stays open for a few minutes after the gate is solved.
  final DateTime? parentUnlockedUntil;

  bool get hasProfile => profile != null;

  bool isParentUnlocked(DateTime now) => parentUnlockedUntil != null && now.isBefore(parentUnlockedUntil!);

  AppSessionState copyWith({
    SessionStatus? status,
    ChildProfile? profile,
    bool clearProfile = false,
    AppSettings? settings,
    DateTime? parentUnlockedUntil,
    bool clearParentUnlock = false,
  }) => AppSessionState(
    status: status ?? this.status,
    profile: clearProfile ? null : profile ?? this.profile,
    settings: settings ?? this.settings,
    parentUnlockedUntil: clearParentUnlock ? null : parentUnlockedUntil ?? this.parentUnlockedUntil,
  );

  @override
  List<Object?> get props => [status, profile, settings, parentUnlockedUntil];
}

/// App-wide state: who is playing, parent settings, and parent-area access.
class AppSessionCubit extends Cubit<AppSessionState> {
  AppSessionCubit(this._profiles, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      super(const AppSessionState());

  static const parentUnlockWindow = Duration(minutes: 5);

  final ProfileRepository _profiles;
  final DateTime Function() _clock;

  Future<void> start() async {
    final profile = await _profiles.currentProfile();
    final settings = await _profiles.settings();
    emit(AppSessionState(status: SessionStatus.ready, profile: profile, settings: settings));
  }

  /// Re-reads profile and settings (after cloud backup changes them) without
  /// closing the parent area.
  Future<void> refresh() async {
    final profile = await _profiles.currentProfile();
    final settings = await _profiles.settings();
    emit(state.copyWith(profile: profile, clearProfile: profile == null, settings: settings));
  }

  Future<void> createProfile({required AgeBand ageBand, required AppLanguage language, String? nickname}) async {
    final profile = await _profiles.createProfile(ageBand: ageBand, language: language, nickname: nickname);
    emit(state.copyWith(profile: profile));
  }

  Future<void> updateProfile(ChildProfile profile) async {
    await _profiles.updateProfile(profile);
    emit(state.copyWith(profile: profile));
  }

  Future<void> updateSettings(AppSettings settings) async {
    emit(state.copyWith(settings: settings));
    await _profiles.saveSettings(settings);
  }

  void unlockParent() => emit(state.copyWith(parentUnlockedUntil: _clock().add(parentUnlockWindow)));

  void lockParent() => emit(state.copyWith(clearParentUnlock: true));

  bool get isParentUnlocked => state.isParentUnlocked(_clock());

  Future<void> deleteAllLearningData() async {
    await _profiles.deleteAllLearningData();
    final settings = await _profiles.settings();
    emit(AppSessionState(status: SessionStatus.ready, settings: settings));
  }
}
