import 'dart:async';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../profile/domain/profile.dart';

/// Why a cloud call failed, in terms the parent screens can explain.
enum CloudFailure {
  /// This build has no backend configured (no `--dart-define`s).
  notConfigured,

  /// The parent is not signed in.
  notSignedIn,

  /// No connection, or the server did not answer in time.
  network,

  /// The server refused: a wrong or expired code, or a rejected write.
  rejected,
}

class CloudException implements Exception {
  const CloudException(this.failure, [this.detail]);

  final CloudFailure failure;
  final String? detail;

  @override
  String toString() => 'CloudException(${failure.name}${detail == null ? '' : ': $detail'})';
}

/// The parent's backend account. Only the parent area uses it, behind the
/// grown-up gate; the child never signs in.
abstract interface class ParentAccount {
  /// False when this build has no backend: cloud backup is then unavailable.
  bool get isAvailable;

  /// Email of the signed-in parent, or null.
  String? get signedInEmail;

  /// Emails a one-time sign-in code. Creates the account on first use.
  Future<void> sendCode(String email);

  /// Signs in with the emailed code.
  Future<void> verifyCode(String email, String code);

  Future<void> signOut();

  /// Appends to the consent history for cloud backup.
  Future<void> recordBackupConsent({required bool granted});

  /// Creates the child's backend profile (nickname, age band, locale only) and
  /// returns its id.
  Future<String> createChildProfile(ChildProfile profile);

  /// Keeps the backend copy in step with edits made in Settings.
  Future<void> updateChildProfile(String remoteId, ChildProfile profile);

  /// Queues erasure of the parent account and every child's data
  /// (carried out by the `process-deletions` edge function).
  Future<void> requestDeletion();
}

/// Used when the build has no backend configured.
class DisabledParentAccount implements ParentAccount {
  const DisabledParentAccount();

  static const _error = CloudException(CloudFailure.notConfigured);

  @override
  bool get isAvailable => false;

  @override
  String? get signedInEmail => null;

  @override
  Future<void> sendCode(String email) async => throw _error;

  @override
  Future<void> verifyCode(String email, String code) async => throw _error;

  @override
  Future<void> signOut() async {}

  @override
  Future<void> recordBackupConsent({required bool granted}) async => throw _error;

  @override
  Future<String> createChildProfile(ChildProfile profile) async => throw _error;

  @override
  Future<void> updateChildProfile(String remoteId, ChildProfile profile) async => throw _error;

  @override
  Future<void> requestDeletion() async => throw _error;
}

class SupabaseParentAccount implements ParentAccount {
  SupabaseParentAccount(this._client);

  final SupabaseClient _client;
  static const _timeout = Duration(seconds: 20);

  @override
  bool get isAvailable => true;

  @override
  String? get signedInEmail => _client.auth.currentUser?.email;

  String get _uid {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw const CloudException(CloudFailure.notSignedIn);
    return id;
  }

  @override
  Future<void> sendCode(String email) =>
      _call(() => _client.auth.signInWithOtp(email: email.trim(), shouldCreateUser: true));

  @override
  Future<void> verifyCode(String email, String code) =>
      _call(() => _client.auth.verifyOTP(type: OtpType.email, email: email.trim(), token: code.trim()));

  @override
  Future<void> signOut() async {
    try {
      // Local sign-out works offline; the server session simply expires.
      await _client.auth.signOut(scope: SignOutScope.local);
    } catch (_) {}
  }

  @override
  Future<void> recordBackupConsent({required bool granted}) => _call(
    () => _client.from('parent_consents').insert({
      'parent_id': _uid,
      'purpose': 'cloud_backup',
      'status': granted ? 'granted' : 'withdrawn',
    }),
  );

  @override
  Future<String> createChildProfile(ChildProfile profile) => _call(() async {
    final row = await _client
        .from('child_profiles')
        .insert({'parent_id': _uid, ..._fields(profile)})
        .select('id')
        .single();
    return row['id'] as String;
  });

  @override
  Future<void> updateChildProfile(String remoteId, ChildProfile profile) =>
      _call(() => _client.from('child_profiles').update(_fields(profile)).eq('id', remoteId));

  @override
  Future<void> requestDeletion() => _call(() => _client.rpc<Object?>('request_account_deletion'));

  /// Only what the privacy policy lists: no real names, no birth dates.
  static Map<String, Object?> _fields(ChildProfile p) => {
    'nickname': p.nickname,
    'age_band': p.ageBand.code,
    'locale': p.language.tag,
  };

  static Future<T> _call<T>(Future<T> Function() body) async {
    try {
      return await body().timeout(_timeout);
    } on CloudException {
      rethrow;
    } on SocketException catch (e) {
      throw CloudException(CloudFailure.network, e.message);
    } on TimeoutException {
      throw const CloudException(CloudFailure.network, 'timeout');
    } on http.ClientException catch (e) {
      throw CloudException(CloudFailure.network, e.message);
    } on AuthRetryableFetchException catch (e) {
      throw CloudException(CloudFailure.network, e.message);
    } on AuthException catch (e) {
      throw CloudException(CloudFailure.rejected, e.message);
    } on PostgrestException catch (e) {
      throw CloudException(CloudFailure.rejected, e.message);
    }
  }
}
