import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../learning/data/content_repository.dart';
import '../profile/domain/profile.dart';
import 'content_packs.dart';

class PackItem extends Equatable {
  const PackItem({
    required this.language,
    required this.builtInVersion,
    this.installedVersion,
    this.remote,
    this.busy = false,
    this.error,
  });

  final AppLanguage language;
  final int builtInVersion;
  final int? installedVersion;
  final ContentPack? remote;
  final bool busy;
  final PackError? error;

  int get activeVersion =>
      installedVersion != null && installedVersion! > builtInVersion ? installedVersion! : builtInVersion;
  bool get isDownloaded => installedVersion != null;
  bool get canUpdate => remote != null && remote!.version > activeVersion;

  PackItem copyWith({
    int? installedVersion,
    bool clearInstalled = false,
    bool? busy,
    PackError? error,
    bool clearError = false,
  }) => PackItem(
    language: language,
    builtInVersion: builtInVersion,
    installedVersion: clearInstalled ? null : installedVersion ?? this.installedVersion,
    remote: remote,
    busy: busy ?? this.busy,
    error: clearError ? null : error ?? this.error,
  );

  @override
  List<Object?> get props => [language, builtInVersion, installedVersion, remote, busy, error];
}

class OfflineState extends Equatable {
  const OfflineState({this.items = const [], this.loading = true, this.catalogError});

  final List<PackItem> items;
  final bool loading;

  /// Set when the online catalogue could not be read (built-in still works).
  final PackError? catalogError;

  OfflineState copyWith({
    List<PackItem>? items,
    bool? loading,
    PackError? catalogError,
    bool clearCatalogError = false,
  }) => OfflineState(
    items: items ?? this.items,
    loading: loading ?? this.loading,
    catalogError: clearCatalogError ? null : catalogError ?? this.catalogError,
  );

  @override
  List<Object?> get props => [items, loading, catalogError];
}

/// Offline library (canvas screens 24 and 29): built-in languages, newer
/// packs from the backend, and download / remove with typed errors.
class OfflineCubit extends Cubit<OfflineState> {
  OfflineCubit({
    required this._catalog,
    required this._downloader,
    required this._store,
    required this._content,
  }) : super(const OfflineState());

  final PackCatalog _catalog;
  final PackDownloader _downloader;
  final PackStore _store;
  final ContentRepository _content;

  Future<void> load() async {
    emit(state.copyWith(loading: true, clearCatalogError: true));
    var remote = const <ContentPack>[];
    PackError? catalogError;
    try {
      remote = await _catalog.fetch();
    } on PackException catch (e) {
      catalogError = e.error;
    } on Object {
      catalogError = PackError.failed;
    }

    final items = <PackItem>[];
    for (final language in AppLanguage.values) {
      final builtIn = await _content.bundledVersion(language.tag).then((v) => v, onError: (_) => 0);
      final candidates = remote.where((p) => p.localeTag == language.tag).toList()
        ..sort((a, b) => b.version.compareTo(a.version));
      items.add(
        PackItem(
          language: language,
          builtInVersion: builtIn,
          installedVersion: await _store.installedVersion(language.tag),
          remote: candidates.firstOrNull,
        ),
      );
    }
    emit(OfflineState(items: items, loading: false, catalogError: catalogError));
  }

  Future<void> download(AppLanguage language) async {
    final item = _item(language);
    final pack = item?.remote;
    if (item == null || pack == null || item.busy) return;
    _replace(item.copyWith(busy: true, clearError: true));
    try {
      final bytes = await _downloader.download(pack.url);
      await _store.install(pack, bytes);
      _content.invalidate(language.tag);
      _replace(_item(language)!.copyWith(busy: false, installedVersion: pack.version));
    } on PackException catch (e) {
      _replace(_item(language)!.copyWith(busy: false, error: e.error));
    } on Object {
      _replace(_item(language)!.copyWith(busy: false, error: PackError.failed));
    }
  }

  Future<void> remove(AppLanguage language) async {
    final item = _item(language);
    if (item == null || item.busy) return;
    await _store.remove(language.tag);
    _content.invalidate(language.tag);
    _replace(item.copyWith(clearInstalled: true, clearError: true));
  }

  PackItem? _item(AppLanguage language) => state.items.where((i) => i.language == language).firstOrNull;

  void _replace(PackItem item) {
    if (isClosed) return;
    emit(state.copyWith(items: [for (final i in state.items) i.language == item.language ? item : i]));
  }
}
