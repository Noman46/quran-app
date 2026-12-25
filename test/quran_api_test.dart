import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:quran_app/data/quran_api.dart';

// Copied from the API character for character: the order of the vowel marks
// matters, and retyping the Arabic does not preserve it.
const _bismillah =
    '\u0628\u0650\u0633\u0652\u0645\u0650 \u0671\u0644\u0644\u0651\u064E\u0647\u0650 \u0671\u0644\u0631\u0651\u064E\u062D\u0652\u0645\u064E\u0670\u0646\u0650 \u0671\u0644\u0631\u0651\u064E\u062D\u0650\u064A\u0645\u0650';
const _mulkStart = '\u062A\u064E\u0628\u064E\u0670\u0631\u064E\u0643\u064E \u0671\u0644\u0651\u064E\u0630\u0650\u0649';
const _tinFirstVerse =
    '\u0628\u0651\u0650\u0633\u0652\u0645\u0650 \u0671\u0644\u0644\u0651\u064E\u0647\u0650 \u0671\u0644\u0631\u0651\u064E\u062D\u0652\u0645\u064E\u0670\u0646\u0650 \u0671\u0644\u0631\u0651\u064E\u062D\u0650\u064A\u0645\u0650 \u0648\u064E\u0671\u0644\u062A\u0651\u0650\u064A\u0646\u0650 \u0648\u064E\u0671\u0644\u0632\u0651\u064E\u064A\u0652\u062A\u064F\u0648\u0646\u0650';
const _tinStart =
    '\u0648\u064E\u0671\u0644\u062A\u0651\u0650\u064A\u0646\u0650 \u0648\u064E\u0671\u0644\u0632\u0651\u064E\u064A\u0652\u062A\u064F\u0648\u0646\u0650';

Map<String, dynamic> _edition(String id, List<int> numbers, {String Function(int)? text, bool audio = false}) => {
  'edition': {'identifier': id},
  'ayahs': [
    for (final n in numbers)
      {'numberInSurah': n, 'text': text?.call(n) ?? 't$n', if (audio) 'audio': 'https://cdn.example/$id/$n.mp3'},
  ],
};

/// A fake API serving a three-verse surah, and 1:1 for the Bismillah.
QuranApi _api({List<int> voiceNumbers = const [1, 2, 3], String firstVerse = '$_bismillah $_mulkStart'}) {
  return QuranApi(
    MockClient((req) async {
      final List<Map<String, dynamic>> data;
      // The reciter is the third edition asked for.
      final reciter = req.url.pathSegments.last.split(',')[2];
      if (req.url.path.contains('/ayah/1:1/')) {
        data = [
          {
            'edition': {'identifier': 'quran-uthmani'},
            'text': '\ufeff$_bismillah',
          },
          {
            'edition': {'identifier': 'en.sahih'},
            'text': 'In the name of Allah',
          },
          {
            'edition': {'identifier': reciter},
            'text': '',
            'audio': 'https://cdn.example/$reciter/b.mp3',
          },
          {
            'edition': {'identifier': 'en.walk'},
            'text': '',
            'audio': 'https://cdn.example/en.walk/b.mp3',
          },
        ];
      } else {
        data = [
          _edition('quran-uthmani', [1, 2, 3], text: (n) => n == 1 ? firstVerse : 'a$n'),
          _edition('en.sahih', [1, 2, 3], text: (n) => 'e$n'),
          _edition(reciter, [1, 2, 3], audio: true),
          _edition('en.walk', voiceNumbers, audio: true),
        ];
      }
      return http.Response.bytes(utf8.encode(jsonEncode({'code': 200, 'data': data})), 200);
    }),
  );
}

void main() {
  test('a surah starts with the Bismillah as verse 0, removed from verse 1', () async {
    final verses = await _api().fetchVerses(67);
    expect(verses.map((v) => v.number), [0, 1, 2, 3]);
    expect(verses[0].arabic, _bismillah);
    expect(verses[0].translation, 'In the name of Allah');
    expect(verses[0].arabicAudio, endsWith('ar.alafasy/b.mp3'));
    expect(verses[1].arabic, _mulkStart);
    expect(verses[1].translation, 'e1');
    expect(verses[1].arabicAudio, endsWith('ar.alafasy/1.mp3'));
    expect(verses[1].translationAudio, endsWith('en.walk/1.mp3'));
  });

  test('the Bismillah is removed even when its first word is vowelled differently', () {
    expect(QuranApi.stripBismillah(_tinFirstVerse), _tinStart);
  });

  test('Al-Fatihah and At-Tawbah get no extra Bismillah', () async {
    expect((await _api(firstVerse: _bismillah).fetchVerses(1)).map((v) => v.number), [1, 2, 3]);
    expect(
      (await _api(firstVerse: 'بَرَآءَةٌۭ مِّنَ ٱللَّهِ').fetchVerses(9)).first.arabic,
      'بَرَآءَةٌۭ مِّنَ ٱللَّهِ',
    );
  });

  test('refuses a surah whose audio does not line up with its text', () {
    expect(_api(voiceNumbers: [1, 2]).fetchVerses(67), throwsA(isA<QuranApiException>()));
    expect(_api(voiceNumbers: [1, 3, 2]).fetchVerses(67), throwsA(isA<QuranApiException>()));
  });

  test('plays the chosen reciter, Bismillah included', () async {
    final api = _api();
    final husary = await api.fetchVerses(67, reciter: 'ar.husary');
    expect(husary.map((v) => v.arabicAudio), everyElement(contains('ar.husary/')));
    // The Bismillah is cached per reciter, not shared between them.
    final alafasy = await api.fetchVerses(67);
    expect(alafasy.map((v) => v.arabicAudio), everyElement(contains('ar.alafasy/')));
  });
}
