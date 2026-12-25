import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quran_app/features/special/special_data.dart';

/// Verses in each surah used by the special passages.
const _ayahCount = {
  1: 7,
  2: 286,
  3: 200,
  18: 110,
  21: 112,
  48: 29,
  67: 30,
  81: 29,
  82: 19,
  84: 25,
  99: 8,
  109: 6,
  112: 4,
  113: 5,
  114: 6,
};

void main() {
  final data = SpecialData.fromJson(
    jsonDecode(File('assets/special/passages.json').readAsStringSync()) as Map<String, dynamic>,
  );

  test('the report\'s 15 entries and 4 supplications are all there', () {
    expect(data.passages.where((p) => p.group == PassageGroup.ayat), hasLength(6));
    expect(data.passages.where((p) => p.group == PassageGroup.surahs), hasLength(9));
    expect(data.passages.where((p) => p.group == PassageGroup.duas), hasLength(4));
    expect(data.notUsed, hasLength(6));
    expect(data.passages.map((p) => p.id).toSet(), hasLength(data.passages.length));
  });

  test('every passage has valid verses and complete, linked hadith', () {
    for (final p in data.passages) {
      expect(p.segments, isNotEmpty, reason: p.title);
      for (final s in p.segments) {
        expect(_ayahCount, contains(s.surah), reason: p.title);
        expect(s.from >= 1 && s.from <= s.to && s.to <= _ayahCount[s.surah]!, isTrue, reason: '${p.title} $s');
      }
      expect(p.hadiths, isNotEmpty, reason: p.title);
      for (final h in p.hadiths) {
        expect(h.url, startsWith('https://sunnah.com/'), reason: h.ref);
        for (final field in [h.ref, h.narrator, h.arabic, h.translation, h.grade]) {
          expect(field.trim(), isNotEmpty, reason: '${p.title}: ${h.ref}');
        }
      }
    }
  });

  test('the well-known passages cover the right verses', () {
    List<(int, int, int)> verses(String title) => [
      for (final s in data.passages.firstWhere((p) => p.title == title).segments) (s.surah, s.from, s.to),
    ];
    expect(verses('Ayat al-Kursi'), [(2, 255, 255)]);
    expect(verses('The last two ayat of Surat al-Baqarah'), [(2, 285, 286)]);
    expect(verses('The first ten ayat of Surat al-Kahf'), [(18, 1, 10)]);
    expect(verses('Surat al-Mulk'), [(67, 1, 30)]);
  });
}
