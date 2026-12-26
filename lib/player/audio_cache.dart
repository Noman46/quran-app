// StreamAudioSource is marked experimental in just_audio; it is pinned to
// 0.10 in pubspec.yaml, and is what LockCachingAudioSource builds on.
// ignore_for_file: experimental_member_use

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

import '../core/config.dart';
import '../core/providers.dart';

/// Verse audio kept on the device: the verses about to play are downloaded
/// ahead ([prefetch]), and stay for replaying until the cache is full, when
/// the least recently played go first.
///
/// Files are named after their address, e.g. `128_ar.alafasy_262.mp3`.
class AudioCache {
  AudioCache({required this.directory, http.Client? client, this.limit = Config.audioCacheLimit, this.concurrency = 3})
    : _client = client ?? http.Client();

  /// The folder the cache lives in (in an `audio` folder inside it).
  final Future<Directory> Function() directory;
  final http.Client _client;

  /// Most bytes kept. Going over it removes the least recently played
  /// files, down to 90% of it.
  final int limit;

  /// Most downloads at once.
  final int concurrency;

  Future<Directory>? _dir;
  Future<Directory> get dir => _dir ??= () async {
    final d = Directory('${(await directory()).path}/audio');
    await d.create(recursive: true);
    return d;
  }();

  final _inFlight = <String, Future<File?>>{};
  final _queue = <String>[];
  var _running = 0;

  /// Files that may not be removed to make room: the ones about to play.
  var _protected = <String>{};

  /// Files of downloaded surahs: never removed to make room.
  var pinned = <String>{};

  /// File name to size and when last used; read from the folder when first
  /// needed.
  Map<String, ({int size, DateTime used})>? _index;

  static final _unsafe = RegExp(r'[^A-Za-z0-9._-]');

  /// The file name for the audio at [url].
  static String nameFor(String url) {
    final segments = Uri.parse(url).pathSegments;
    final i = segments.indexOf('audio');
    return (i >= 0 ? segments.sublist(i + 1) : segments).join('_').replaceAll(_unsafe, '_');
  }

  Future<File> _fileFor(String url) async => File('${(await dir).path}/${nameFor(url)}');

  /// The file for [url] if it is on the device.
  Future<File?> cached(String url) async {
    final f = await _fileFor(url);
    return await f.exists() ? f : null;
  }

  /// The file for [url] once a download of it in progress finishes; null if
  /// none is in progress or it fails.
  Future<File?> pending(String url) => _inFlight[nameFor(url)] ?? Future.value();

  /// Downloads [urls] that are not on the device yet, a few at a time, in
  /// order. Replaces the previous list: what was waiting from it and is not
  /// in this one is dropped.
  void prefetch(List<String> urls) {
    _protected = {for (final u in urls) nameFor(u)};
    _queue
      ..clear()
      ..addAll(urls.where((u) => !_inFlight.containsKey(nameFor(u))));
    _pump();
  }

  void _pump() {
    while (_running < concurrency && _queue.isNotEmpty) {
      _running++;
      unawaited(
        download(_queue.removeAt(0)).whenComplete(() {
          _running--;
          _pump();
        }),
      );
    }
  }

  /// Downloads [url] unless it is on the device; the file, or null if the
  /// download failed.
  Future<File?> download(String url) {
    final name = nameFor(url);
    // The callback must not return the removed future: whenComplete would
    // wait for it, which is itself.
    return _inFlight[name] ??= _download(url, name).whenComplete(() {
      _inFlight.remove(name);
    });
  }

  Future<File?> _download(String url, String name) async {
    final file = await _fileFor(url);
    if (await file.exists()) {
      touch(url);
      return file;
    }
    try {
      final res = await _client.get(Uri.parse(url)).timeout(const Duration(seconds: 60));
      if (res.statusCode != 200 || res.bodyBytes.isEmpty) return null;
      // Written aside first, so a half-written file is never played.
      final part = File('${file.path}.part');
      await part.writeAsBytes(res.bodyBytes, flush: true);
      await part.rename(file.path);
      (await _loadIndex())[name] = (size: res.bodyBytes.length, used: DateTime.now());
      await _evict();
      return file;
    } on Exception {
      return null;
    }
  }

  /// Notes that [url] was just played, so it is kept longer.
  void touch(String url) {
    final name = nameFor(url);
    final now = DateTime.now();
    final entry = _index?[name];
    if (entry != null) _index![name] = (size: entry.size, used: now);
    unawaited(() async {
      try {
        await (await _fileFor(url)).setLastModified(now);
      } on Exception {
        // Only affects which files are removed first.
      }
    }());
  }

  Future<Map<String, ({int size, DateTime used})>> _loadIndex() async {
    if (_index case final index?) return index;
    final index = <String, ({int size, DateTime used})>{};
    await for (final e in (await dir).list()) {
      if (e is! File) continue;
      final name = e.uri.pathSegments.last;
      if (name.endsWith('.part')) {
        if (!_inFlight.containsKey(name.substring(0, name.length - 5))) await e.delete();
        continue;
      }
      final stat = await e.stat();
      index[name] = (size: stat.size, used: stat.modified);
    }
    return _index ??= index;
  }

  Future<void> _evict() async {
    final index = await _loadIndex();
    var total = index.values.fold(0, (n, e) => n + e.size);
    if (total <= limit) return;
    // Downloaded surahs stay, so make room within what they leave.
    final kept = _sum(index, pinned);
    final target = kept + (limit - kept) * 0.9;
    final oldest = index.entries.toList()..sort((a, b) => a.value.used.compareTo(b.value.used));
    final d = (await dir).path;
    for (final e in oldest) {
      if (total <= target) break;
      if (pinned.contains(e.key) || _protected.contains(e.key) || _inFlight.containsKey(e.key)) continue;
      try {
        await File('$d/${e.key}').delete();
      } on FileSystemException {
        // Already gone.
      }
      index.remove(e.key);
      total -= e.value.size;
    }
  }

  static int _sum(Map<String, ({int size, DateTime used})> index, Iterable<String> names) =>
      names.fold(0, (n, name) => n + (index[name]?.size ?? 0));

  /// Bytes used by the files called [names].
  Future<int> sizeOf(Iterable<String> names) async => _sum(await _loadIndex(), names);

  /// About how many bytes [urls] take, counting what is on the device
  /// already. Asks the server for the size of a spread of them only, as a
  /// long surah has hundreds. Throws if it cannot tell.
  Future<int> estimate(List<String> urls, {int samples = 24}) async {
    if (urls.isEmpty) return 0;
    final n = urls.length < samples ? urls.length : samples;
    var next = 0, total = 0;
    // A few at a time: opening a connection for each is slower than reusing
    // them.
    Future<void> work() async {
      while (next < n) {
        final url = urls[next++ * urls.length ~/ n];
        final size = await _sizeAt(url);
        total += size;
      }
    }

    await Future.wait([for (var i = 0; i < 4; i++) work()]);
    return total * urls.length ~/ n;
  }

  Future<int> _sizeAt(String url) async {
    if ((await _loadIndex())[nameFor(url)] case final entry?) return entry.size;
    final res = await _client.head(Uri.parse(url)).timeout(const Duration(seconds: 20));
    final length = int.tryParse(res.headers['content-length'] ?? '');
    if (res.statusCode != 200 || length == null) throw HttpException('No size for the audio', uri: Uri.parse(url));
    return length;
  }

  /// Bytes used on the device.
  Future<int> usage() async => (await _loadIndex()).values.fold<int>(0, (n, e) => n + e.size);

  /// Removes every file but those of downloaded surahs and those about to
  /// play or being downloaded.
  Future<void> clear() async => remove([...(await _loadIndex()).keys]);

  /// Removes the files called [names], with the same exceptions.
  Future<void> remove(Iterable<String> names) async {
    final index = await _loadIndex();
    final d = (await dir).path;
    for (final name in names) {
      if (pinned.contains(name) || _protected.contains(name) || _inFlight.containsKey(name)) continue;
      try {
        await File('$d/$name').delete();
      } on FileSystemException {
        // Already gone.
      }
      index.remove(name);
    }
  }

  static final _contentRange = RegExp(r'bytes (\d+)-(\d+)/(\d+|\*)');

  /// Streams bytes [start] to [end] (exclusive) of [url] from the server,
  /// for audio not on the device.
  Future<StreamAudioResponse> stream(String url, int? start, int? end) async {
    final req = http.Request('GET', Uri.parse(url));
    if (start != null || end != null) req.headers['range'] = 'bytes=${start ?? 0}-${end == null ? '' : end - 1}';
    final res = await _client.send(req).timeout(const Duration(seconds: 30));
    if (res.statusCode != 200 && res.statusCode != 206) {
      throw HttpException('Server error (${res.statusCode})', uri: req.url);
    }
    final range = _contentRange.firstMatch(res.headers['content-range'] ?? '');
    final offset = res.statusCode == 206 && range != null ? int.parse(range[1]!) : 0;
    final total = range == null ? res.contentLength : int.tryParse(range[3]!);
    return StreamAudioResponse(
      sourceLength: total,
      contentLength: res.contentLength,
      offset: offset,
      stream: res.stream,
      contentType: res.headers['content-type'] ?? 'audio/mpeg',
    );
  }
}

final audioCacheProvider = Provider<AudioCache>(
  (ref) => AudioCache(directory: getApplicationSupportDirectory)
    // From the start, so nothing downloaded is removed before the list of
    // downloads is first shown.
    ..pinned = {for (final d in ref.read(localStoreProvider).downloads) ...(d['files'] as List).cast<String>()},
);

/// A verse's audio, played from the device when it is there (or about to
/// be, being downloaded ahead), else streamed from the server. Resolved
/// when the player asks for it, so audio downloaded after the playlist was
/// built is still played from the device.
class CachedAudioSource extends StreamAudioSource {
  CachedAudioSource(this.url, this.cache, {super.tag});
  final String url;
  final AudioCache cache;

  @override
  Future<StreamAudioResponse> request([int? start, int? end]) async {
    final file = await cache.cached(url) ?? await cache.pending(url);
    if (file == null) return cache.stream(url, start, end);
    cache.touch(url);
    final length = await file.length();
    final from = start ?? 0, to = end ?? length;
    return StreamAudioResponse(
      sourceLength: length,
      contentLength: to - from,
      offset: from,
      stream: file.openRead(from, to),
      contentType: 'audio/mpeg',
    );
  }
}
