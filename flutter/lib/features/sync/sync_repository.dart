import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../learning/data/progress_repository.dart';

/// Pushes finished activities to the backend when the parent has turned on
/// cloud backup and is signed in. Safe to call repeatedly: the server ignores
/// attempts it has already seen (see `sync_progress` in the backend).
abstract interface class SyncRepository {
  Future<int> pushPending({required String remoteProfileId});
}

/// Used when Supabase is not configured (default for local builds).
class DisabledSyncRepository implements SyncRepository {
  const DisabledSyncRepository();

  @override
  Future<int> pushPending({required String remoteProfileId}) async => 0;
}

class SupabaseSyncRepository implements SyncRepository {
  SupabaseSyncRepository(this._client, this._progress);

  final SupabaseClient _client;
  final ProgressRepository _progress;

  @override
  Future<int> pushPending({required String remoteProfileId}) async {
    if (_client.auth.currentSession == null) return 0;
    final pending = await _progress.unsyncedAttempts();
    if (pending.isEmpty) return 0;

    final payload = [
      for (final a in pending)
        {
          'client_attempt_id': a.clientAttemptId,
          'activity_id': a.activityId,
          'correct_count': a.correctCount,
          'total_count': a.totalCount,
          'hints_used': a.hintsUsed,
          'stars': a.stars,
          'completed_at': a.completedAt.toUtc().toIso8601String(),
        },
    ];

    await _client
        .rpc<Object?>('sync_progress', params: {'p_profile_id': remoteProfileId, 'p_attempts': payload})
        .timeout(const Duration(seconds: 20));
    await _progress.markSynced(pending.map((a) => a.clientAttemptId));
    return pending.length;
  }
}
