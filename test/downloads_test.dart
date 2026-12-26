import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quran_app/core/providers.dart';
import 'package:quran_app/data/local_store.dart';
import 'package:quran_app/data/models.dart';
import 'package:quran_app/data/quran_api.dart';
import 'package:quran_app/features/downloads/downloads.dart';
import 'package:quran_app/player/audio_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _ar(int n) => 'https://cdn.example/quran/audio/128/ar.x/$n.mp3';
String _en(int n) => 'https://cdn.example/quran/audio/192/en.walk/$n.mp3';

/// Verses whose audio files are numbered [ns]; every file is 100 bytes.
List<Verse> _verses(List<int> ns) => [
  for (final n in ns) Verse(number: n, arabic: '', translation: '', arabicAudio: _ar(n), translationAudio: _en(n)),
];

const _a = (surah: 110, reciter: 'ar.x');
const _b = (surah: 111, reciter: 'ar.x');

void main() {
  late Directory tmp;
  late LocalStore store;
  var failing = false;
  Completer<void>? hold;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = LocalStore(await SharedPreferences.getInstance());
    tmp = await Directory.systemTemp.createTemp('downloads_test');
    failing = false;
    hold = null;
  });
  tearDown(() => tmp.delete(recursive: true));

  (ProviderContainer, AudioCache) launch({int limit = 1 << 30}) {
    final cache = AudioCache(
      directory: () async => tmp,
      limit: limit,
      client: MockClient((req) async {
        await hold?.future;
        if (failing) return http.Response('', 500);
        if (req.method == 'HEAD') return http.Response('', 200, headers: {'content-length': '100'});
        return http.Response.bytes(List.filled(100, 1), 200);
      }),
    )..pinned = {for (final d in store.downloads) ...(d['files'] as List).cast<String>()};
    final c = ProviderContainer(
      overrides: [localStoreProvider.overrideWithValue(store), audioCacheProvider.overrideWithValue(cache)],
    );
    addTearDown(c.dispose);
    return (c, cache);
  }

  test('downloads Arabic and translation, and remembers it on the next launch', () async {
    final (c, cache) = launch();
    await c.read(downloadsProvider.notifier).start(_a, _verses([1, 2, 3]));
    expect(c.read(downloadsProvider).done[_a]!.bytes, 600);
    expect(c.read(downloadsProvider).active, isEmpty);
    expect(await cache.cached(_ar(3)), isNotNull);
    expect(await cache.cached(_en(3)), isNotNull);
    final (again, _) = launch();
    expect(again.read(downloadsProvider).done[_a]!.files, hasLength(6));
  });

  test('is never removed to make room for played audio, even after a restart', () async {
    final (c, _) = launch(limit: 1000);
    await c.read(downloadsProvider.notifier).start(_a, _verses([1, 2, 3]));
    final (_, cache) = launch(limit: 1000);
    for (var n = 10; n < 20; n++) {
      await cache.download(_ar(n));
    }
    for (final n in [1, 2, 3]) {
      expect(await cache.cached(_ar(n)), isNotNull);
      expect(await cache.cached(_en(n)), isNotNull);
    }
    expect(await cache.usage(), lessThanOrEqualTo(1000));
    await cache.clear();
    expect(await cache.usage(), 600);
  });

  test('deleting keeps the files another download shares', () async {
    final (c, cache) = launch();
    final d = c.read(downloadsProvider.notifier);
    await d.start(_a, _verses([1, 20]));
    await d.start(_b, _verses([1, 30]));
    await d.delete([_a]);
    expect(await cache.cached(_ar(20)), isNull);
    expect(await cache.cached(_ar(1)), isNotNull);
    expect(await cache.cached(_ar(30)), isNotNull);
    expect(store.downloads, hasLength(1));
  });

  test('stops at the limit and says so', () async {
    final (c, _) = launch(limit: 350);
    await c.read(downloadsProvider.notifier).start(_a, _verses([1, 2, 3]));
    expect(c.read(downloadsProvider).done, isEmpty);
    expect(c.read(downloadsProvider).active[_a]!.error, contains('Not enough room'));
  });

  test('a failed download can be tried again', () async {
    final (c, _) = launch();
    final d = c.read(downloadsProvider.notifier);
    failing = true;
    await d.start(_a, _verses([1]));
    expect(c.read(downloadsProvider).active[_a]!.error, contains('connection'));
    failing = false;
    await d.start(_a, _verses([1]));
    expect(c.read(downloadsProvider).done, contains(_a));
    expect(c.read(downloadsProvider).active, isEmpty);
  }, timeout: const Timeout(Duration(seconds: 20)));

  test('a cancelled download is not kept, and the next one still runs', () async {
    final (c, _) = launch();
    final d = c.read(downloadsProvider.notifier);
    hold = Completer();
    final first = d.start(_a, _verses([1, 2, 3, 4, 5]));
    final second = d.start(_b, _verses([9]));
    await pumpEventQueue();
    d.cancel(_a);
    hold!.complete();
    await Future.wait([first, second]);
    expect(c.read(downloadsProvider).done.keys, [_b]);
    expect(c.read(downloadsProvider).active, isEmpty);
  });

  test('estimates the size from a few files', () async {
    final (_, cache) = launch();
    expect(await cache.estimate([for (var n = 1; n <= 286; n++) _ar(n)]), 28600);
    expect(await cache.estimate([_ar(1)]), 100);
  });

  test('sizes read well', () {
    expect(sizeLabel(1 << 30), '1 GB');
    expect(sizeLabel(170 * 1024 * 1024), '170 MB');
    expect(sizeLabel(1536 * 1024), '1.5 MB');
  });

  test('the surah list opens offline once fetched, and a damaged copy is fetched again', () async {
    var online = true, asked = 0;
    QuranApi api() => QuranApi(
      MockClient((req) async {
        asked++;
        if (!online) throw http.ClientException('offline');
        return http.Response(
          '{"data":[{"number":1,"name":"x","englishName":"Al-Faatiha","englishNameTranslation":"The Opening",'
          '"numberOfAyahs":7}]}',
          200,
        );
      }),
      () async => tmp,
    );
    await api().fetchSurahs();
    online = false;
    expect((await api().fetchSurahs()).single.englishName, 'Al-Faatiha');
    expect(asked, 1);
    File('${tmp.path}/text/surah.json').writeAsStringSync('{"broken');
    await expectLater(api().fetchSurahs(), throwsA(isA<QuranApiException>()));
    online = true;
    expect(await api().fetchSurahs(), hasLength(1));
  });
}
