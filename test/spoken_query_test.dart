import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:quran_app/data/models.dart';
import 'package:quran_app/features/search/spoken_query.dart';

void main() {
  final surahs = [
    for (final j in (jsonDecode(File('test/fixtures/surahs.json').readAsStringSync()) as List))
      SurahInfo.fromJson(j as Map<String, dynamic>),
  ];
  String? target(String said) {
    final t = spokenTarget(spokenQuery(said, surahs), surahs);
    return t == null ? null : '${t.surah.number}:${t.from}-${t.to}';
  }

  test('surahs by name or number', () {
    expect(target('Surah Rahman'), '55:1-78');
    expect(target('Play Surah Al Kahf.'), '18:1-110');
    expect(target('surah yaseen'), '36:1-83');
    expect(target('Surah 36'), '36:1-83');
    expect(target('chapter thirty six'), '36:1-83');
    expect(target('play Rahman'), '55:1-78');
    expect(target('سورة الكهف'), '18:1-110');
  });

  test('verses and ranges', () {
    expect(target('Surah Kahf verse 10'), '18:10-10');
    expect(target('Kahf verse one to ten'), '18:1-10');
    expect(target('Chapter 2, verse 255'), '2:255-255');
    expect(target('chapter two verse two hundred and fifty five'), '2:255-255');
    expect(target('Al-Baqarah verses 285 to 286'), '2:285-286');
    expect(target('2:255'), '2:255-255');
    expect(target('سورة الكهف آية ١٠'), '18:10-10');
  });

  test('other words are searched as said', () {
    expect(spokenQuery('Patience', surahs), 'Patience');
    expect(spokenQuery('Ayatul Kursi.', surahs), 'Ayatul Kursi');
    expect(spokenQuery('one God', surahs), 'one God');
    expect(target('those who are patient'), isNull);
    expect(target('Ayatul Kursi'), isNull);
  });
}
