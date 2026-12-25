import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quran_app/data/models.dart';
import 'package:quran_app/features/search/search_engine.dart';

void main() {
  final surahs = [
    for (final j in (jsonDecode(File('test/fixtures/surahs.json').readAsStringSync()) as List))
      SurahInfo.fromJson(j as Map<String, dynamic>),
  ];
  String first(String q) => searchSurahs(surahs, q).firstOrNull?.englishName ?? '(none)';

  group('surah names', () {
    test('match in any common spelling', () {
      expect(first('rahman'), 'Ar-Rahmaan');
      expect(first('rehman'), 'Ar-Rahmaan');
      expect(first('Ar-Rahman'), 'Ar-Rahmaan');
      expect(first('yasin'), 'Yaseen');
      expect(first('ikhlas'), 'Al-Ikhlaas');
      expect(first('fatihah'), 'Al-Faatiha');
      expect(first('imran'), 'Aal-i-Imraan');
      expect(first('mulk'), 'Al-Mulk');
    });

    test('forgive small typos and partial names', () {
      expect(first('baqra'), 'Al-Baqara');
      expect(first('bakara'), 'Al-Baqara');
      expect(first('kahaf'), 'Al-Kahf');
      expect(first('baq'), 'Al-Baqara');
      expect(first('al-ba'), 'Al-Baqara');
    });

    test('match by number, meaning and Arabic name', () {
      expect(first('55'), 'Ar-Rahmaan');
      expect(first('the cow'), 'Al-Baqara');
      expect(first('opening'), 'Al-Faatiha');
      expect(first('الرحمن'), 'Ar-Rahmaan');
    });

    test('nothing for unrelated words', () {
      expect(searchSurahs(surahs, 'xqzv'), isEmpty);
    });
  });

  group('references', () {
    String? ref(String q) {
      final r = parseReference(q, surahs);
      return r == null ? null : '${r.surah.number}:${r.from}-${r.to}';
    }

    test('by number and by name', () {
      expect(ref('2:255'), '2:255-255');
      expect(ref('55 10-11'), '55:10-11');
      expect(ref('55:10–11'), '55:10-11');
      expect(ref('kahf 10'), '18:10-10');
      expect(ref('al-baqarah 285-286'), '2:285-286');
      expect(ref('kahf 1-10'), '18:1-10');
    });

    test('refuses verses that do not exist and plain words', () {
      expect(ref('1:8'), isNull);
      expect(ref('115:1'), isNull);
      expect(ref('patience'), isNull);
      expect(ref('55'), isNull);
    });
  });

  group('verses', () {
    final text = QuranText.fromLists(
      [
        [
          'In the name of Allah, the Entirely Merciful, the Especially Merciful.',
          '[All] praise is [due] to Allah, Lord of the worlds -',
        ],
        [
          'So which of the favors of your Lord would you deny?',
          'Indeed, Allah is Forgiving and Merciful.',
          'Seek help through patience and prayer.',
        ],
      ],
      [
        ['بسم الله الرحمن الرحيم', 'الحمد لله رب العالمين'],
        ['فبأي آلاء ربكما تكذبان', 'إن الله غفور رحيم', 'واستعينوا بالصبر والصلاة'],
      ],
    );
    List<String> found(String q, {int? surah}) => [
      for (final i in searchVerses(text, q, surah: surah).hits) '${text.surahs[i]}:${text.verses[i]}',
    ];

    test('find partial words in any order', () {
      expect(found('forgiv'), ['2:2']);
      expect(found('merciful allah'), ['1:1', '2:2']);
      expect(found('PATIENCE'), ['2:3']);
    });

    test('put the words together as typed first', () {
      expect(found('lord'), ['1:2', '2:1']);
      expect(found('your lord'), ['2:1']);
      expect(found('allah merciful'), ['1:1', '2:2']);
    });

    test('fall back to words inside other words', () {
      final r = searchVerses(text, 'giving');
      expect(r.anywhere, isTrue);
      expect([for (final i in r.hits) text.verses[i]], [2]);
    });

    test('search the Arabic without vowel marks', () {
      expect(found('الرَّحِيم'), ['1:1', '2:2']);
      expect(found('الصبر'), ['2:3']);
      expect(found('رب'), ['1:2', '2:1']);
    });

    test('keep to one surah', () {
      expect(found('merciful', surah: 2), ['2:2']);
    });

    test('ignore one-letter searches', () {
      expect(found('a'), isEmpty);
    });

    test('kept on the device and read back the same', () {
      final again = QuranText.fromCompact(jsonDecode(jsonEncode(text.toCompact())) as Map<String, dynamic>);
      expect(again.en, text.en);
      expect(again.surahs, text.surahs);
      expect(again.verses, text.verses);
    });
  });

  test('highlights the matching words', () {
    final pieces = highlight('Indeed, Allah is Forgiving and Merciful.', ['forgiv', 'merc'], arabic: false);
    expect(
      [
        for (final (t, hit) in pieces)
          if (hit) t,
      ],
      ['Forgiving', 'Merciful.'],
    );
    expect(pieces.map((p) => p.$1).join(), 'Indeed, Allah is Forgiving and Merciful.');
  });

  test('strips the Bismillah from the Arabic of first verses', () {
    List<int> body(List<List<String>> surahs) => utf8.encode(
      jsonEncode({
        'data': {
          'surahs': [
            for (final s in surahs)
              {
                'ayahs': [
                  for (final t in s) {'text': t},
                ],
              },
          ],
        },
      }),
    );
    final t = QuranText.fromEditions(
      body([
        ['In the name'],
        ['Alif, Lam, Meem.'],
      ]),
      body([
        ['بسم الله الرحمن الرحيم'],
        ['بسم الله الرحمن الرحيم الم'],
      ]),
    );
    expect(t.ar, ['بسم الله الرحمن الرحيم', 'الم']);
  });
}
