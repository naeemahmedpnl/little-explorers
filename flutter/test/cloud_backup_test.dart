import 'package:drift/drift.dart' show DatabaseConnection;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:little_explorers/core/database/app_database.dart';
import 'package:little_explorers/core/design_system/app_theme.dart';
import 'package:little_explorers/features/learning/data/progress_repository.dart';
import 'package:little_explorers/features/learning/domain/learning_rules.dart';
import 'package:little_explorers/features/parent_area/sign_in_page.dart';
import 'package:little_explorers/features/profile/data/profile_repository.dart';
import 'package:little_explorers/features/profile/domain/profile.dart';
import 'package:little_explorers/features/sync/cloud_backup.dart';
import 'package:little_explorers/features/sync/parent_account.dart';
import 'package:little_explorers/features/sync/sync_repository.dart';
import 'package:little_explorers/l10n/l10n.dart';

import 'helpers.dart';

/// In-memory stand-in for the Supabase parent account.
class FakeParentAccount implements ParentAccount {
  String? email;
  CloudException? failWith;
  final consents = <bool>[];
  final created = <ChildProfile>[];
  final updated = <String>[];
  var deletionRequests = 0;
  String? codeSentTo;

  Future<void> _maybeFail() async {
    if (failWith != null) throw failWith!;
  }

  @override
  bool get isAvailable => true;

  @override
  String? get signedInEmail => email;

  @override
  Future<void> sendCode(String email) async {
    await _maybeFail();
    codeSentTo = email;
  }

  @override
  Future<void> verifyCode(String email, String code) async {
    await _maybeFail();
    if (code != '123456') throw const CloudException(CloudFailure.rejected);
    this.email = email;
  }

  @override
  Future<void> signOut() async => email = null;

  @override
  Future<void> recordBackupConsent({required bool granted}) async {
    await _maybeFail();
    consents.add(granted);
  }

  @override
  Future<String> createChildProfile(ChildProfile profile) async {
    await _maybeFail();
    created.add(profile);
    return 'remote-${created.length}';
  }

  @override
  Future<void> updateChildProfile(String remoteId, ChildProfile profile) async {
    await _maybeFail();
    updated.add(remoteId);
  }

  @override
  Future<void> requestDeletion() async {
    await _maybeFail();
    deletionRequests++;
  }
}

class FakeSync implements SyncRepository {
  final pushedTo = <String>[];

  @override
  Future<int> pushPending({required String remoteProfileId}) async {
    pushedTo.add(remoteProfileId);
    return 1;
  }
}

void main() {
  late AppDatabase db;
  late ProfileRepository profiles;
  late FakeParentAccount account;
  late FakeSync sync;
  late CloudBackupService backup;

  setUp(() async {
    db = memoryDatabase();
    profiles = ProfileRepository(db);
    account = FakeParentAccount();
    sync = FakeSync();
    backup = CloudBackupService(account: account, sync: sync, profiles: profiles);
    await profiles.createProfile(ageBand: AgeBand.fiveToSix, language: AppLanguage.enUS, nickname: 'Comet');
  });

  tearDown(() => db.close());

  group('CloudBackupService', () {
    test('enable needs a signed-in parent and leaves backup off otherwise', () async {
      await expectLater(
        backup.enable(),
        throwsA(isA<CloudException>().having((e) => e.failure, 'failure', CloudFailure.notSignedIn)),
      );
      expect((await profiles.settings()).cloudBackup, isFalse);
      expect(account.consents, isEmpty);
    });

    test('enable records consent, links the profile once and syncs', () async {
      account.email = 'parent@example.com';
      await backup.enable();

      expect(account.consents, [true]);
      expect(account.created.single.nickname, 'Comet');
      expect((await profiles.currentProfile())!.remoteId, 'remote-1');
      expect((await profiles.settings()).cloudBackup, isTrue);
      expect(sync.pushedTo, ['remote-1']);

      // Turning it on again reuses the same backend profile.
      await backup.enable();
      expect(account.created, hasLength(1));
    });

    test('a failed enable keeps backup off', () async {
      account
        ..email = 'parent@example.com'
        ..failWith = const CloudException(CloudFailure.network);
      await expectLater(backup.enable(), throwsA(isA<CloudException>()));
      expect((await profiles.settings()).cloudBackup, isFalse);
      expect((await profiles.currentProfile())!.remoteId, isNull);
    });

    test('syncNow does nothing while backup is off and never throws', () async {
      account.email = 'parent@example.com';
      expect(await backup.syncNow(), 0);
      expect(sync.pushedTo, isEmpty);

      await backup.enable();
      account.failWith = const CloudException(CloudFailure.network);
      expect(await backup.syncNow(), 0);
    });

    test('disable withdraws consent once and stops syncing', () async {
      account.email = 'parent@example.com';
      await backup.enable();
      await backup.disable();
      await backup.disable();
      expect(account.consents, [true, false]);
      expect((await profiles.settings()).cloudBackup, isFalse);
      sync.pushedTo.clear();
      await backup.syncNow();
      expect(sync.pushedTo, isEmpty);
    });

    test('sign out forgets the backend profile so another account starts fresh', () async {
      account.email = 'parent@example.com';
      await backup.enable();
      await backup.signOut();
      expect(account.email, isNull);
      expect((await profiles.currentProfile())!.remoteId, isNull);
      expect((await profiles.settings()).cloudBackup, isFalse);

      account.email = 'other@example.com';
      await backup.enable();
      expect(account.created, hasLength(2));
    });

    test('deleteCloudData requests erasure and signs out; offline it throws', () async {
      await backup.deleteCloudData(); // not signed in: nothing to do
      expect(account.deletionRequests, 0);

      account
        ..email = 'parent@example.com'
        ..failWith = const CloudException(CloudFailure.network);
      await expectLater(backup.deleteCloudData(), throwsA(isA<CloudException>()));
      expect(account.email, isNotNull);

      account.failWith = null;
      await backup.deleteCloudData();
      expect(account.deletionRequests, 1);
      expect(account.email, isNull);
    });

    test('without a backend, backup reports notConfigured', () async {
      final off = CloudBackupService(account: const DisabledParentAccount(), sync: sync, profiles: profiles);
      expect(off.isAvailable, isFalse);
      await expectLater(
        off.enable(),
        throwsA(isA<CloudException>().having((e) => e.failure, 'failure', CloudFailure.notConfigured)),
      );
      expect(await off.syncNow(), 0);
    });
  });

  test('upgrading a version 1 database adds the remote id and keeps the profile', () async {
    final v1 = AppDatabase.forTesting(
      DatabaseConnection(
        NativeDatabase.memory(
          setup: (raw) {
            raw.execute(
              'CREATE TABLE child_profiles (id TEXT NOT NULL PRIMARY KEY, nickname TEXT, '
              'age_band TEXT NOT NULL, locale_tag TEXT NOT NULL, created_at TEXT NOT NULL)',
            );
            raw.execute("INSERT INTO child_profiles VALUES ('p1', 'Nova', '6-7', 'de-DE', '2026-01-01T00:00:00.000Z')");
            raw.execute('PRAGMA user_version = 1');
          },
        ),
        closeStreamsSynchronously: true,
      ),
    );
    final profile = await ProfileRepository(v1).currentProfile();
    expect(profile!.nickname, 'Nova');
    expect(profile.remoteId, isNull);
    await ProfileRepository(v1).setRemoteId('p1', 'remote-9');
    expect((await ProfileRepository(v1).currentProfile())!.remoteId, 'remote-9');
    await v1.close();
  });

  test('attempts recorded before backup are pushed by the real repository flow', () async {
    // Guards the contract SupabaseSyncRepository relies on: unsynced attempts
    // are listed until marked synced.
    final progress = ProgressRepository(db);
    final p = (await profiles.currentProfile())!;
    await progress.recordAttempt(
      profileId: p.id,
      result: const ActivityResult(
        activityId: 'a',
        worldId: 'number_city',
        skill: 'counting',
        correctFirstTry: 4,
        total: 5,
        hintsUsed: 1,
      ),
    );
    final pending = await progress.unsyncedAttempts();
    expect(pending, hasLength(1));
    await progress.markSynced(pending.map((a) => a.clientAttemptId));
    expect(await progress.unsyncedAttempts(), isEmpty);
  });

  testWidgets('sign-in page sends a code, rejects a wrong one and pops true', (tester) async {
    bool? result;
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () async => result = await context.push<bool>('/sign-in'),
              child: const Text('open'),
            ),
          ),
        ),
        GoRoute(path: '/sign-in', builder: (_, _) => const ParentSignInPage()),
      ],
    );
    await tester.pumpWidget(
      RepositoryProvider.value(
        value: backup,
        child: MaterialApp.router(
          routerConfig: router,
          theme: AppTheme.build(const Locale('en', 'US'), useGoogleFonts: false),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'not-an-email');
    await tester.tap(find.text('Send code'));
    await tester.pump();
    expect(find.text('Enter a valid email address.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'parent@example.com');
    await tester.tap(find.text('Send code'));
    await tester.pumpAndSettle();
    expect(account.codeSentTo, 'parent@example.com');
    expect(find.text('We sent a code to parent@example.com.'), findsOneWidget);

    await tester.enterText(find.byType(TextField), '000000');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.textContaining("That code didn't work"), findsOneWidget);

    await tester.enterText(find.byType(TextField), '123456');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
    expect(account.email, 'parent@example.com');
  });
}
