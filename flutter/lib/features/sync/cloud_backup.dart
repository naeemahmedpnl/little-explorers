import 'package:flutter/foundation.dart';

import '../profile/data/profile_repository.dart';
import 'parent_account.dart';
import 'sync_repository.dart';

/// Turns cloud backup on and off and keeps the backend in step.
///
/// Backup is off by default. Turning it on needs a signed-in parent, records
/// consent, creates the child's backend profile once and then pushes progress.
/// Everything else in the app keeps working offline whatever happens here.
class CloudBackupService {
  CloudBackupService({required this.account, required this.sync, required this.profiles});

  final ParentAccount account;
  final SyncRepository sync;
  final ProfileRepository profiles;

  bool get isAvailable => account.isAvailable;
  String? get signedInEmail => account.signedInEmail;
  bool get isSignedIn => signedInEmail != null;

  /// Throws [CloudException]; the setting stays off if anything fails.
  Future<void> enable() async {
    if (!account.isAvailable) throw const CloudException(CloudFailure.notConfigured);
    if (!isSignedIn) throw const CloudException(CloudFailure.notSignedIn);

    await account.recordBackupConsent(granted: true);
    final profile = await profiles.currentProfile();
    if (profile != null && profile.remoteId == null) {
      final remoteId = await account.createChildProfile(profile);
      await profiles.setRemoteId(profile.id, remoteId);
    }
    await profiles.saveSettings((await profiles.settings()).copyWith(cloudBackup: true));
    await syncNow();
  }

  /// Stops syncing at once; withdrawing consent on the server is best effort.
  Future<void> disable() async {
    final settings = await profiles.settings();
    await profiles.saveSettings(settings.copyWith(cloudBackup: false));
    if (!settings.cloudBackup || !isSignedIn) return;
    try {
      await account.recordBackupConsent(granted: false);
    } catch (e) {
      debugPrint('[backup] could not record withdrawn consent: $e');
    }
  }

  /// Turns backup off and forgets the link to the backend profile, so a
  /// different parent account never receives this child's progress.
  Future<void> signOut() async {
    await disable();
    final profile = await profiles.currentProfile();
    if (profile != null) await profiles.setRemoteId(profile.id, null);
    await account.signOut();
  }

  /// Pushes finished activities. Safe to call any time: does nothing unless
  /// backup is on and a parent is signed in, and never throws.
  Future<int> syncNow() async {
    try {
      if (!account.isAvailable || !isSignedIn) return 0;
      final settings = await profiles.settings();
      final profile = await profiles.currentProfile();
      final remoteId = profile?.remoteId;
      if (!settings.cloudBackup || profile == null || remoteId == null) return 0;
      await account.updateChildProfile(remoteId, profile);
      return await sync.pushPending(remoteProfileId: remoteId);
    } catch (e) {
      debugPrint('[backup] sync skipped: $e');
      return 0;
    }
  }

  /// Before wiping the device: asks the server to erase the family's cloud
  /// data and signs out. Throws [CloudException] (for example when offline) so
  /// the caller can stop and keep the device data until it succeeds.
  Future<void> deleteCloudData() async {
    if (!account.isAvailable || !isSignedIn) return;
    await account.requestDeletion();
    await account.signOut();
  }
}
