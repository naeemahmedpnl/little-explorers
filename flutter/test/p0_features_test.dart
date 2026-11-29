import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:little_explorers/features/learning/data/content_repository.dart';
import 'package:little_explorers/features/learning/domain/learning_content.dart';
import 'package:little_explorers/features/learning/presentation/trace_board.dart';
import 'package:little_explorers/features/offline/content_packs.dart';
import 'package:little_explorers/features/offline/offline_cubit.dart';
import 'package:little_explorers/features/profile/domain/profile.dart';

String packJson({int version = 2, String locale = 'en-US'}) => jsonEncode({
  'locale': locale,
  'version': version,
  'worlds': <Object>[],
  'activities': [
    {
      'id': 'alphabet_letters_001',
      'world': 'alphabet_forest',
      'module': 'letter_explorer',
      'skill': 'letter_recognition',
      'type': 'choose_symbol',
      'title': 'Letters v$version',
      'questions': [
        {
          'prompt': 'Find B',
          'options': ['B', 'D'],
          'answer': 'B',
          'hint': 'h',
          'praise': 'p',
        },
      ],
    },
  ],
});

ContentPack packFor(Uint8List bytes, {int version = 2, String? sha}) => ContentPack(
  id: 'en-US-core',
  localeTag: 'en-US',
  version: version,
  sizeBytes: bytes.length,
  url: Uri.parse('https://example.test/en-US/content-v$version.json'),
  sha256: sha ?? sha256.convert(bytes).toString(),
);

class FakeCatalog implements PackCatalog {
  FakeCatalog(this.packs, {this.error});

  final List<ContentPack> packs;
  final PackError? error;

  @override
  Future<List<ContentPack>> fetch() async {
    if (error != null) throw PackException(error!);
    return packs;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Tracing coverage', () {
    const strokes = <TraceStroke>[
      [(x: 100, y: 40), (x: 100, y: 260)],
    ];

    test('ink along the stroke covers it', () {
      final ink = [
        [for (var y = 40.0; y <= 260; y += 5) Offset(104, y)],
      ];
      expect(TraceBoard.coverage(strokes, ink).single, 1.0);
    });

    test('ink far from the stroke does not count', () {
      final ink = [
        [for (var y = 40.0; y <= 260; y += 5) Offset(220, y)],
      ];
      expect(TraceBoard.coverage(strokes, ink).single, 0.0);
    });

    test('tracing half the stroke is not enough', () {
      final ink = [
        [for (var y = 40.0; y <= 150; y += 5) Offset(100, y)],
      ];
      expect(TraceBoard.coverage(strokes, ink).single, lessThan(TraceBoard.requiredCoverage));
    });
  });

  group('ContentParser — new activity types', () {
    String activity(Map<String, Object?> question, String type) => jsonEncode({
      'locale': 'en-US',
      'worlds': <Object>[],
      'activities': [
        {
          'id': 'a',
          'world': 'w',
          'module': 'm',
          'skill': 's',
          'type': type,
          'title': 't',
          'questions': [question],
        },
      ],
    });

    test('trace questions are answered by tracing', () {
      final c = ContentParser.parse(
        activity({
          'prompt': 'Trace A',
          'letter': 'A',
          'strokes': [
            [
              [150, 40],
              [70, 260],
            ],
          ],
          'hint': 'h',
          'praise': 'p',
        }, 'trace_letter'),
      );
      final q = c.activities['a']!.questions.single;
      expect(q.visual, isA<TraceVisual>());
      expect(q.isCorrect(TraceVisual.traceAnswer), isTrue);
    });

    test('trace points must stay on the 300 × 300 grid', () {
      final raw = activity({
        'prompt': 'p',
        'letter': 'A',
        'strokes': [
          [
            [0, 0],
            [400, 10],
          ],
        ],
        'hint': 'h',
        'praise': 'p',
      }, 'trace_letter');
      expect(() => ContentParser.parse(raw), throwsFormatException);
    });

    test('phonics options need a label in the content language', () {
      final raw = activity({
        'prompt': 'p',
        'sound': 'b',
        'options': ['ball', 'sun'],
        'answer': 'ball',
        'labels': {'ball': 'Ball'},
        'hint': 'h',
        'praise': 'p',
      }, 'phonics_picture');
      expect(() => ContentParser.parse(raw), throwsFormatException);
    });
  });

  group('PackStore', () {
    late PackStore store;

    setUp(() => store = PackStore(Directory.systemTemp.createTempSync('packs')));

    test('installs a verified pack and reports its version', () async {
      final bytes = Uint8List.fromList(utf8.encode(packJson()));
      await store.install(packFor(bytes), bytes);
      expect(await store.installedVersion('en-US'), 2);
      expect(await store.readContent('en-US'), contains('Letters v2'));
    });

    test('rejects bytes that do not match the checksum', () async {
      final bytes = Uint8List.fromList(utf8.encode(packJson()));
      await expectLater(
        store.install(packFor(bytes, sha: 'deadbeef'), bytes),
        throwsA(isA<PackException>().having((e) => e.error, 'error', PackError.damaged)),
      );
      expect(await store.readContent('en-US'), isNull, reason: 'nothing half-installed');
    });

    test('rejects a pack that is not valid lesson content', () async {
      final bytes = Uint8List.fromList(utf8.encode('{"not": "content"}'));
      await expectLater(
        store.install(packFor(bytes), bytes),
        throwsA(isA<PackException>().having((e) => e.error, 'error', PackError.damaged)),
      );
    });

    test('remove deletes the installed pack', () async {
      final bytes = Uint8List.fromList(utf8.encode(packJson()));
      await store.install(packFor(bytes), bytes);
      await store.remove('en-US');
      expect(await store.installedVersion('en-US'), isNull);
    });
  });

  group('ContentRepository with downloaded packs', () {
    test('uses a downloaded pack only when it is newer than built-in content', () async {
      final newer = ContentRepository(downloaded: (_) async => packJson(version: 2));
      expect((await newer.load('en-US')).activities['alphabet_letters_001']!.title, 'Letters v2');

      final older = ContentRepository(downloaded: (_) async => packJson(version: 0));
      expect((await older.load('en-US')).version, 1);
    });

    test('a broken download falls back to built-in content', () async {
      final repo = ContentRepository(downloaded: (_) async => '{broken');
      expect((await repo.load('en-US')).activities, isNotEmpty);
    });
  });

  group('OfflineCubit', () {
    late PackStore store;
    late Uint8List bytes;

    setUp(() {
      store = PackStore(Directory.systemTemp.createTempSync('packs'));
      bytes = Uint8List.fromList(utf8.encode(packJson()));
    });

    OfflineCubit cubit({PackCatalog? catalog, http.Client? client}) => OfflineCubit(
      catalog: catalog ?? FakeCatalog([packFor(bytes)]),
      downloader: PackDownloader(client: client ?? MockClient((_) async => http.Response.bytes(bytes, 200))),
      store: store,
      content: ContentRepository(downloaded: store.readContent),
    );

    test('lists every language as built in and offers the newer pack', () async {
      final c = cubit();
      await c.load();
      expect(c.state.items.map((i) => i.language), AppLanguage.values);
      final en = c.state.items.firstWhere((i) => i.language == AppLanguage.enUS);
      expect(en.builtInVersion, 1);
      expect(en.canUpdate, isTrue);
      await c.close();
    });

    test('downloading installs the pack', () async {
      final c = cubit();
      await c.load();
      await c.download(AppLanguage.enUS);
      final en = c.state.items.firstWhere((i) => i.language == AppLanguage.enUS);
      expect(en.installedVersion, 2);
      expect(en.canUpdate, isFalse);
      expect(en.error, isNull);
      await c.close();
    });

    test('no connection shows the no-internet error and keeps built-in content', () async {
      final c = cubit(client: MockClient((_) async => throw http.ClientException('offline')));
      await c.load();
      await c.download(AppLanguage.enUS);
      final en = c.state.items.firstWhere((i) => i.language == AppLanguage.enUS);
      expect(en.error, PackError.noInternet);
      expect(en.isDownloaded, isFalse);
      await c.close();
    });

    test('a server error is reported as a failed download', () async {
      final c = cubit(client: MockClient((_) async => http.Response('nope', 500)));
      await c.load();
      await c.download(AppLanguage.enUS);
      expect(c.state.items.firstWhere((i) => i.language == AppLanguage.enUS).error, PackError.failed);
      await c.close();
    });

    test('an unreachable catalogue still lists built-in languages', () async {
      final c = cubit(catalog: FakeCatalog(const [], error: PackError.noInternet));
      await c.load();
      expect(c.state.catalogError, PackError.noInternet);
      expect(c.state.items, hasLength(AppLanguage.values.length));
      await c.close();
    });
  });
}
