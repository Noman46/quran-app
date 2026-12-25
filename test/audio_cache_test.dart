import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quran_app/player/audio_cache.dart';

const _base = 'https://cdn.islamic.network/quran/audio/128/ar.alafasy';
String _url(int n) => '$_base/$n.mp3';

void main() {
  late Directory tmp;
  late List<String> requested;

  /// A server where verse n's audio is n × 100 bytes of the value n.
  http.Client server({Completer<void>? hold}) => MockClient((req) async {
    requested.add(req.url.toString());
    if (hold != null) await hold.future;
    final n = int.parse(req.url.pathSegments.last.split('.').first);
    if (n == 404) return http.Response('', 404);
    return http.Response.bytes(List.filled(n * 100, n % 256), 200);
  });

  AudioCache cache(http.Client client, {int limit = 1 << 30, int concurrency = 3}) =>
      AudioCache(directory: () async => tmp, client: client, limit: limit, concurrency: concurrency);

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('audio_cache_test');
    requested = [];
  });
  tearDown(() => tmp.delete(recursive: true));

  test('names files after their address', () {
    expect(AudioCache.nameFor(_url(262)), '128_ar.alafasy_262.mp3');
    expect(AudioCache.nameFor('https://cdn.islamic.network/quran/audio/192/en.walk/1.mp3'), '192_en.walk_1.mp3');
  });

  test('downloads once and then serves from the device', () async {
    final c = cache(server());
    expect(await c.cached(_url(3)), isNull);
    final f = await c.download(_url(3));
    expect(await f!.length(), 300);
    expect(await c.cached(_url(3)), isNotNull);
    await c.download(_url(3));
    await Future.wait([c.download(_url(4)), c.download(_url(4))]);
    expect(requested, [_url(3), _url(4)]);
    expect(await c.usage(), 700);
  });

  test('prefetches in order, a few at a time, and drops what is no longer wanted', () async {
    final hold = Completer<void>();
    final c = cache(server(hold: hold), concurrency: 2);
    c.prefetch([_url(1), _url(2), _url(3), _url(4)]);
    await pumpEventQueue();
    expect(requested, [_url(1), _url(2)]);
    // Moved on: 3 and 4 are no longer wanted.
    c.prefetch([_url(5), _url(6)]);
    hold.complete();
    await pumpEventQueue();
    while (await c.cached(_url(6)) == null) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(requested, [_url(1), _url(2), _url(5), _url(6)]);
  });

  test('a player asking for audio being downloaded waits for it', () async {
    final hold = Completer<void>();
    final c = cache(server(hold: hold));
    c.prefetch([_url(7)]);
    await pumpEventQueue();
    final waiting = c.pending(_url(7));
    hold.complete();
    expect(await (await waiting)!.length(), 700);
    expect(await c.pending(_url(8)), isNull);
  });

  test('a failed download leaves nothing behind', () async {
    final c = cache(server());
    expect(await c.download(_url(404)), isNull);
    expect(await c.cached(_url(404)), isNull);
    expect(tmp.listSync(recursive: true).whereType<File>(), isEmpty);
  });

  test('over the limit, the least recently played go first, never the ones about to play', () async {
    final c = cache(server(), limit: 1000);
    for (final n in [1, 2, 3]) {
      await c.download(_url(n)); // 100, 200, 300 bytes
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    c.touch(_url(1)); // played again: now the most recent
    c.prefetch([_url(2)]); // about to play
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await c.download(_url(5)); // 500 bytes: 1100 in all, over 1000
    expect(await c.cached(_url(3)), isNull, reason: 'least recently used');
    expect(await c.cached(_url(1)), isNotNull);
    expect(await c.cached(_url(2)), isNotNull);
    expect(await c.cached(_url(5)), isNotNull);
    expect(await c.usage(), 800);
  });

  test('the folder is read back on the next launch, and can be cleared', () async {
    await cache(server()).download(_url(2));
    final again = cache(server());
    expect(await again.usage(), 200);
    await again.clear();
    expect(await again.usage(), 0);
    expect(await again.cached(_url(2)), isNull);
  });

  test('plays from the device when there, else streams the range asked for', () async {
    final c = cache(server());
    await c.download(_url(5));
    final local = await CachedAudioSource(_url(5), c).request(100, 200);
    expect((local.offset, local.contentLength, local.sourceLength), (100, 100, 500));
    expect((await local.stream.expand((b) => b).toList()).length, 100);

    final remote = cache(
      MockClient(
        (req) async => http.Response.bytes(
          List.filled(50, 1),
          206,
          headers: {'content-range': 'bytes 10-59/900', 'content-type': 'audio/mpeg'},
        ),
      ),
    );
    final r = await CachedAudioSource(_url(9), remote).request(10, 60);
    expect((r.offset, r.contentLength, r.sourceLength), (10, 50, 900));
  });
}
