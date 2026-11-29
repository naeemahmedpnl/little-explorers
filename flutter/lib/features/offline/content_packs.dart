import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:equatable/equatable.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../learning/data/content_repository.dart';

/// A downloadable lesson pack published by the content team
/// (`content_packs` table + `content-packs` storage bucket).
class ContentPack extends Equatable {
  const ContentPack({
    required this.id,
    required this.localeTag,
    required this.version,
    required this.sizeBytes,
    required this.url,
    required this.sha256,
  });

  final String id;
  final String localeTag;
  final int version;
  final int sizeBytes;
  final Uri url;
  final String sha256;

  @override
  List<Object?> get props => [id, localeTag, version, sizeBytes, url, sha256];
}

/// Why a pack operation failed. Each maps to its own parent-facing message.
enum PackError { noInternet, damaged, storageFull, failed }

class PackException implements Exception {
  const PackException(this.error, [this.cause]);

  final PackError error;
  final Object? cause;

  @override
  String toString() => 'PackException($error, $cause)';
}

/// Lists published packs.
abstract interface class PackCatalog {
  Future<List<ContentPack>> fetch();
}

/// Used when no backend is configured: only built-in content exists.
class EmptyPackCatalog implements PackCatalog {
  const EmptyPackCatalog();

  @override
  Future<List<ContentPack>> fetch() async => const [];
}

class SupabasePackCatalog implements PackCatalog {
  SupabasePackCatalog(this._client, {required this.storageBaseUrl});

  final SupabaseClient _client;

  /// e.g. `https://<project>.supabase.co/storage/v1/object/public/content-packs/`
  final String storageBaseUrl;

  @override
  Future<List<ContentPack>> fetch() async {
    final List<Map<String, dynamic>> rows;
    try {
      rows = await _client
          .from('content_packs')
          .select('id, locale, version, download_size, storage_path, sha256')
          .eq('is_published', true)
          .timeout(const Duration(seconds: 15));
    } on SocketException catch (e) {
      throw PackException(PackError.noInternet, e);
    } on TimeoutException catch (e) {
      throw PackException(PackError.noInternet, e);
    }
    return [
      for (final r in rows)
        ContentPack(
          id: r['id'] as String,
          localeTag: r['locale'] as String,
          version: (r['version'] as num).toInt(),
          sizeBytes: (r['download_size'] as num).toInt(),
          url: Uri.parse(storageBaseUrl).resolve(r['storage_path'] as String),
          sha256: r['sha256'] as String,
        ),
    ];
  }
}

/// Fetches pack bytes over HTTPS.
class PackDownloader {
  PackDownloader({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<Uint8List> download(Uri url) async {
    try {
      final response = await _client.get(url).timeout(const Duration(seconds: 60));
      if (response.statusCode != 200) throw PackException(PackError.failed, 'HTTP ${response.statusCode}');
      return response.bodyBytes;
    } on SocketException catch (e) {
      throw PackException(PackError.noInternet, e);
    } on http.ClientException catch (e) {
      throw PackException(PackError.noInternet, e);
    } on TimeoutException catch (e) {
      throw PackException(PackError.noInternet, e);
    }
  }
}

/// Installed packs on disk: `<root>/<locale>/content.json` and `manifest.json`.
class PackStore {
  PackStore(this._root);

  final Directory _root;

  /// errno for "No space left on device" on Android/iOS/macOS/Linux.
  static const _enospc = 28;

  Directory _dir(String localeTag) => Directory('${_root.path}/$localeTag');

  Future<String?> readContent(String localeTag) async {
    final file = File('${_dir(localeTag).path}/content.json');
    return await file.exists() ? file.readAsString() : null;
  }

  Future<int?> installedVersion(String localeTag) async {
    final manifest = File('${_dir(localeTag).path}/manifest.json');
    if (!await manifest.exists()) return null;
    try {
      final json = jsonDecode(await manifest.readAsString()) as Map<String, Object?>;
      return (json['version'] as num?)?.toInt();
    } on FormatException {
      return null;
    }
  }

  /// Verifies [bytes] against the pack checksum and content schema, then
  /// installs atomically: a half-written pack is never visible to the app.
  Future<void> install(ContentPack pack, Uint8List bytes) async {
    if (sha256.convert(bytes).toString() != pack.sha256.toLowerCase()) {
      throw const PackException(PackError.damaged, 'checksum mismatch');
    }
    final String raw;
    try {
      raw = utf8.decode(bytes);
      ContentParser.parse(raw);
    } on FormatException catch (e) {
      throw PackException(PackError.damaged, e);
    }

    final dir = _dir(pack.localeTag);
    final staging = Directory('${dir.path}.staging');
    try {
      if (await staging.exists()) await staging.delete(recursive: true);
      await staging.create(recursive: true);
      await File('${staging.path}/content.json').writeAsString(raw, flush: true);
      await File('${staging.path}/manifest.json').writeAsString(
        jsonEncode({'id': pack.id, 'version': pack.version, 'sha256': pack.sha256}),
        flush: true,
      );
      if (await dir.exists()) await dir.delete(recursive: true);
      await staging.rename(dir.path);
    } on FileSystemException catch (e) {
      if (await staging.exists()) await staging.delete(recursive: true);
      throw PackException(e.osError?.errorCode == _enospc ? PackError.storageFull : PackError.failed, e);
    }
  }

  Future<void> remove(String localeTag) async {
    final dir = _dir(localeTag);
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}
