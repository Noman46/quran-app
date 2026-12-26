import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers.dart';
import '../../data/local_store.dart';
import '../../data/models.dart';
import '../../player/audio_cache.dart';

/// A surah by one reciter.
typedef DownloadKey = ({int surah, String reciter});

/// A surah on the device to listen to offline: its Arabic by one reciter,
/// and the translation voice.
class SurahDownload {
  const SurahDownload({required this.key, required this.bytes, required this.files});
  final DownloadKey key;
  final int bytes;

  /// Its files in the audio cache. Surahs share the Bismillah's.
  final List<String> files;

  Map<String, dynamic> toJson() => {'surah': key.surah, 'reciter': key.reciter, 'bytes': bytes, 'files': files};

  factory SurahDownload.fromJson(Map<String, dynamic> j) => SurahDownload(
    key: (surah: j['surah'] as int, reciter: j['reciter'] as String),
    bytes: j['bytes'] as int,
    files: (j['files'] as List).cast<String>(),
  );
}

/// A download under way, waiting its turn, or (with [error]) stopped.
class DownloadProgress {
  const DownloadProgress({required this.done, required this.total, this.error});
  final int done;
  final int total;
  final String? error;
}

class Downloads {
  const Downloads({required this.done, required this.active});
  final Map<DownloadKey, SurahDownload> done;
  final Map<DownloadKey, DownloadProgress> active;
}

/// The audio files a surah needs, in playing order.
List<String> audioOf(List<Verse> verses) => {
  for (final v in verses) ...[v.arabicAudio, v.translationAudio],
}.toList();

final downloadsProvider = NotifierProvider<DownloadsController, Downloads>(DownloadsController.new);

/// Downloads surahs one after another. They count toward the limit on
/// audio kept on the device, but are never removed to make room.
class DownloadsController extends Notifier<Downloads> {
  static const _workers = 4;
  static const _tries = 3;

  late AudioCache _cache;
  late LocalStore _store;

  /// Files of the downloads not finished yet, kept like the finished ones.
  final _pending = <DownloadKey, Set<String>>{};
  Future<void> _last = Future.value();

  @override
  Downloads build() {
    _cache = ref.read(audioCacheProvider);
    _store = ref.read(localStoreProvider);
    final done = [for (final j in _store.downloads) SurahDownload.fromJson(j)];
    return Downloads(done: {for (final d in done) d.key: d}, active: const {});
  }

  int get limit => _cache.limit;

  /// Bytes taken by downloaded surahs, those under way included.
  Future<int> used() => _cache.sizeOf(_cache.pinned);

  void _pin() =>
      _cache.pinned = {for (final d in state.done.values) ...d.files, for (final files in _pending.values) ...files};

  void _progress(DownloadKey key, DownloadProgress? p) => state = Downloads(
    done: state.done,
    active: {...state.active, key: ?p}..removeWhere((k, _) => p == null && k == key),
  );

  void _setDone(Map<DownloadKey, SurahDownload> done) {
    state = Downloads(done: done, active: state.active);
    _store.downloads = [for (final d in done.values) d.toJson()];
  }

  /// Downloads [verses], the whole of [key]'s surah. Files already on the
  /// device are not fetched again, so trying again carries on.
  Future<void> start(DownloadKey key, List<Verse> verses) {
    if (_pending.containsKey(key) || state.done.containsKey(key)) return Future.value();
    final urls = audioOf(verses);
    final files = {for (final u in urls) AudioCache.nameFor(u)};
    _pending[key] = files;
    _pin();
    _progress(key, DownloadProgress(done: 0, total: urls.length));
    return _last = _last.then((_) async {
      String? error;
      try {
        error = await _run(key, urls, files);
      } on Object {
        error = 'The download stopped. Try again.';
      }
      // Cancelled, and perhaps started again since: not ours to finish.
      if (!identical(_pending[key], files)) return;
      _pending.remove(key);
      if (error == null) {
        _setDone({
          ...state.done,
          key: SurahDownload(key: key, bytes: await _cache.sizeOf(files), files: [...files]),
        });
        _progress(key, null);
      } else {
        _progress(key, DownloadProgress(done: 0, total: urls.length, error: error));
      }
      _pin();
    });
  }

  /// Returns what went wrong, or null.
  Future<String?> _run(DownloadKey key, List<String> urls, Set<String> files) async {
    final left = [...urls.reversed];
    var done = 0;
    String? error;
    bool stopped() => error != null || !identical(_pending[key], files);

    Future<void> work() async {
      while (left.isNotEmpty && !stopped()) {
        final url = left.removeLast();
        var ok = false;
        for (var i = 0; i < _tries && !ok && !stopped(); i++) {
          if (i > 0) await Future<void>.delayed(Duration(seconds: i));
          ok = await _cache.download(url) != null;
        }
        if (stopped()) return;
        if (!ok) {
          error = 'Some audio could not be downloaded. Check your connection and free space.';
        } else if (await used() > limit) {
          error = 'Not enough room: the limit is ${sizeLabel(limit)}. Delete a download first.';
        } else if (!stopped()) {
          _progress(key, DownloadProgress(done: ++done, total: urls.length));
        }
      }
    }

    await Future.wait([for (var i = 0; i < _workers; i++) work()]);
    return error;
  }

  /// Stops a download, or clears one that failed. What it fetched stays as
  /// ordinary played audio does, until room is needed.
  void cancel(DownloadKey key) {
    _pending.remove(key);
    _progress(key, null);
    _pin();
  }

  /// Deletes downloaded surahs from the device.
  Future<void> delete(Iterable<DownloadKey> keys) async {
    final gone = [for (final k in keys) ?state.done[k]];
    _setDone({...state.done}..removeWhere((k, _) => gone.any((d) => d.key == k)));
    _pin();
    // Files another download shares stay pinned, and so are kept.
    await _cache.remove({for (final d in gone) ...d.files});
  }
}

/// "850 KB", "12 MB", "1.2 GB".
String sizeLabel(int bytes) {
  const mb = 1024 * 1024, gb = 1024 * mb;
  if (bytes >= gb) return '${(bytes / gb).toStringAsFixed(1).replaceFirst('.0', '')} GB';
  if (bytes >= 10 * mb) return '${(bytes / mb).round()} MB';
  if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
  return '${(bytes / 1024).ceil()} KB';
}
