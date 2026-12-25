import 'dart:convert';
import 'dart:math' as math;

import '../../data/models.dart';

/// The whole Quran's text for searching: the translation and the Arabic
/// without vowel marks, verse by verse in order, with forms of each made for
/// matching.
class QuranText {
  QuranText({required this.surahs, required this.verses, required this.en, required this.ar})
    : enKey = [for (final t in en) ' ${latinKey(t)}'],
      arKey = [for (final t in ar) ' ${arabicKey(t)}'];

  /// Surah and verse number of each entry.
  final List<int> surahs, verses;
  final List<String> en, ar;

  /// [en] and [ar] as matched: each starts with a space, so " word" finds a
  /// word starting with "word".
  final List<String> enKey, arKey;

  int get length => en.length;

  /// From the two editions as alquran.cloud serves them (`/quran/<edition>`).
  factory QuranText.fromEditions(List<int> enBody, List<int> arBody) {
    List<List<String>> texts(List<int> body) {
      final data = (jsonDecode(utf8.decode(body)) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      return [
        for (final s in (data['surahs'] as List).cast<Map<String, dynamic>>())
          [for (final a in (s['ayahs'] as List).cast<Map<String, dynamic>>()) _clean(a['text'] as String)],
      ];
    }

    final en = texts(enBody), ar = texts(arBody);
    // The first verse of each surah but Al-Fatihah and At-Tawbah carries
    // the Bismillah in front of it.
    for (var s = 0; s < ar.length; s++) {
      if (s != 0 && s != 8 && ar[s].isNotEmpty && ar[s][0].startsWith(_bismillah)) {
        ar[s][0] = ar[s][0].substring(_bismillah.length).trim();
      }
    }
    return QuranText.fromLists(en, ar);
  }

  factory QuranText.fromLists(List<List<String>> en, List<List<String>> ar) {
    if (en.length != ar.length) throw const FormatException('The editions have different surahs');
    final surahs = <int>[], verses = <int>[], enFlat = <String>[], arFlat = <String>[];
    for (var s = 0; s < en.length; s++) {
      if (en[s].length != ar[s].length) throw FormatException('The editions differ in surah ${s + 1}');
      for (var v = 0; v < en[s].length; v++) {
        surahs.add(s + 1);
        verses.add(v + 1);
        enFlat.add(en[s][v]);
        arFlat.add(ar[s][v]);
      }
    }
    return QuranText(surahs: surahs, verses: verses, en: enFlat, ar: arFlat);
  }

  /// The form kept on the device: `{"en": [[verse, ...], ...], "ar": ...}`.
  factory QuranText.fromCompact(Map<String, dynamic> j) {
    List<List<String>> lists(String k) => [for (final s in j[k] as List) (s as List).cast<String>()];
    return QuranText.fromLists(lists('en'), lists('ar'));
  }

  Map<String, dynamic> toCompact() {
    List<List<String>> lists(List<String> flat) {
      final out = <List<String>>[];
      for (var i = 0; i < flat.length; i++) {
        if (verses[i] == 1) out.add([]);
        out.last.add(flat[i]);
      }
      return out;
    }

    return {'en': lists(en), 'ar': lists(ar)};
  }

  static const _bismillah = 'بسم الله الرحمن الرحيم';
  static String _clean(String s) => s.replaceAll('\ufeff', '').trim();
}

final _arabicChar = RegExp(r'[\u0600-\u06FF]');
bool isArabic(String s) => _arabicChar.hasMatch(s);

const _latinFold = {
  'ā': 'a', 'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ī': 'i', 'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', //
  'ū': 'u', 'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', 'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', 'ō': 'o', //
  'ó': 'o', 'ö': 'o', 'ḥ': 'h', 'ṣ': 's', 'ḍ': 'd', 'ṭ': 't', 'ẓ': 'z', 'ç': 'c', 'ñ': 'n',
};
final _apostrophes = RegExp('[\'’‘`ʿʾ]');
final _notLatin = RegExp(r'[^a-z0-9]+');

/// Lower case, accents and apostrophes dropped, anything else between words
/// made one space: "Allah’s Mercy," → "allahs mercy".
String latinKey(String s) {
  final lower = s.toLowerCase();
  final b = StringBuffer();
  for (final r in lower.runes) {
    final c = String.fromCharCode(r);
    b.write(_latinFold[c] ?? c);
  }
  return b.toString().replaceAll(_apostrophes, '').replaceAll(_notLatin, ' ').trim();
}

final _arabicMarks = RegExp('[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]');
final _notArabic = RegExp(r'[^\u0621-\u064A0-9]+');

/// Arabic without vowel marks, with the forms of alif, ya, ta marbuta and
/// hamza seats made one: "ٱلرَّحْمَٰنِ" → "الرحمن".
String arabicKey(String s) => s
    .replaceAll(_arabicMarks, '')
    .replaceAll(RegExp('[أإآٱ]'), 'ا')
    .replaceAll('ى', 'ي')
    .replaceAll('ة', 'ه')
    .replaceAll('ؤ', 'و')
    .replaceAll('ئ', 'ي')
    .replaceAll(_notArabic, ' ')
    .trim();

final _article = RegExp(r'^a[a-z]{0,2} (?=\S)');

/// A surah name as typed in any common spelling, made one form:
/// "Ar-Rahmaan", "rahman" and "rehman" all give "rahman".
String nameKey(String s) {
  var k = latinKey(s).replaceFirst(_article, '').replaceAll(' ', '');
  k = k.replaceAll('ee', 'i').replaceAll('oo', 'u').replaceAll('ou', 'u');
  k = k.replaceAllMapped(RegExp(r'(.)\1+'), (m) => m[1]!);
  k = k.replaceAll('e', 'a').replaceAll('q', 'k').replaceAll(RegExp(r'(?<=a)h$'), '');
  return k;
}

int levenshtein(String a, String b) {
  if (a == b) return 0;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      cur[j] = math.min(math.min(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + cost);
    }
    prev = cur;
  }
  return prev[b.length];
}

/// Whether every word of [query] starts a word in [text] (both as
/// [latinKey] gives them, [text] with a leading space).
bool _allWordsStart(String text, List<String> words) => words.every((w) => text.contains(' $w'));

/// How well [surah] matches [query]: 0 for not at all; higher is better.
int surahScore(SurahInfo surah, String query) {
  final q = query.trim();
  if (q.isEmpty) return 0;
  if (int.tryParse(q) case final n?) return n == surah.number ? 1000 : 0;
  if (isArabic(q)) {
    final k = arabicKey(q);
    return k.isNotEmpty && arabicKey(surah.arabicName).contains(k) ? 900 : 0;
  }
  final k = nameKey(q), n = nameKey(surah.englishName);
  if (k.isEmpty) return 0;
  if (n == k) return 950;
  if (n.startsWith(k)) return 800;
  if (latinKey(surah.englishName).startsWith(latinKey(q))) return 780;
  if (k.length >= 3 && n.contains(k)) return 600;
  final words = latinKey(q).split(' ');
  if (_allWordsStart(' ${latinKey(surah.meaning)}', words)) return 500;
  if (k.length >= 4) {
    // Small typos: compare with the start of the name of about the same
    // length, so "baqra" finds "Al-Baqara" and "kahaf" finds "Al-Kahf".
    final allowed = k.length >= 7 ? 2 : 1;
    var best = allowed + 1;
    for (var len = k.length - 1; len <= k.length + 1; len++) {
      if (len < 1 || len > n.length) continue;
      best = math.min(best, levenshtein(k, n.substring(0, len)));
    }
    if (best <= allowed) return 400 - best * 50;
  }
  return 0;
}

/// The surahs matching [query], best first.
List<SurahInfo> searchSurahs(List<SurahInfo> surahs, String query) {
  final scored = [
    for (final s in surahs)
      if (surahScore(s, query) case final score when score > 0) (s, score),
  ]..sort((a, b) => a.$2 != b.$2 ? b.$2.compareTo(a.$2) : a.$1.number.compareTo(b.$1.number));
  return [for (final (s, _) in scored) s];
}

/// A verse, or verses [from] to [to], of a surah.
typedef VerseRef = ({SurahInfo surah, int from, int to});

final _numberRef = RegExp(r'^(\d{1,3})\s*(?:[:.]\s*|\s+)(\d{1,3})(?:\s*[-–]\s*(\d{1,3}))?$');
final _nameRef = RegExp(r'^(.*?[^\d\s:.].*?)\s*[:\s.]\s*(\d{1,3})(?:\s*[-–]\s*(\d{1,3}))?$');

/// A verse reference such as "2:255", "55 10-11" or "kahf 10", if [query]
/// is one.
VerseRef? parseReference(String query, List<SurahInfo> surahs) {
  final q = query.trim();
  SurahInfo? surah;
  RegExpMatch? m;
  if (_numberRef.firstMatch(q) case final match?) {
    m = match;
    final n = int.parse(match[1]!);
    surah = surahs.where((s) => s.number == n).firstOrNull;
  } else if (_nameRef.firstMatch(q) case final match?) {
    m = match;
    final found = searchSurahs(surahs, match[1]!);
    if (found.isNotEmpty && surahScore(found.first, match[1]!) >= 350) surah = found.first;
  }
  if (surah == null || m == null) return null;
  final from = int.parse(m[2]!);
  if (from < 1 || from > surah.ayahCount) return null;
  final to = m[3] == null ? from : math.min(int.parse(m[3]!), surah.ayahCount);
  if (to < from) return null;
  return (surah: surah, from: from, to: to);
}

/// The words to look for in [query], as matched.
/// In Arabic the article is left out, as words carry prefixes such as و,
/// ب and ال: "الرحيم" also finds "رحيم".
List<String> queryWords(String query) {
  if (isArabic(query)) {
    return [
      for (final w in arabicKey(query).split(' '))
        if (w.isNotEmpty) w.length > 3 && w.startsWith('ال') ? w.substring(2) : w,
    ];
  }
  return [
    for (final w in latinKey(query).split(' '))
      if (w.isNotEmpty) w,
  ];
}

/// Verses whose words match [query]: every word of the query starts a word
/// in the verse, in any order ("forgiv" finds forgive and forgiveness). If
/// none do, words found inside other words count too ([anywhere]). Verses
/// with the words together as typed come first, then in Quran order.
/// Arabic is always matched inside words, because of its prefixes.
/// [surah] keeps to one surah.
({List<int> hits, bool anywhere}) searchVerses(QuranText text, String query, {int? surah}) {
  final words = queryWords(query);
  if (words.isEmpty || words.join().length < 2) return (hits: const [], anywhere: false);
  final arabic = isArabic(query);
  final keys = arabic ? text.arKey : text.enKey;
  final phrase = arabic ? words.join(' ') : ' ${words.join(' ')}';

  List<int> find(bool anywhere) {
    final together = <int>[], apart = <int>[];
    for (var i = 0; i < keys.length; i++) {
      if (surah != null && text.surahs[i] != surah) continue;
      final k = keys[i];
      if (!words.every((w) => k.contains(anywhere ? w : ' $w'))) continue;
      (k.contains(phrase) ? together : apart).add(i);
    }
    return [...together, ...apart];
  }

  if (arabic) return (hits: find(true), anywhere: true);
  final starts = find(false);
  if (starts.isNotEmpty) return (hits: starts, anywhere: false);
  return (hits: find(true), anywhere: true);
}

/// Whether every word of [query] starts a word in one of [texts], e.g. a
/// passage's title.
bool textMatches(String query, Iterable<String> texts) {
  final words = latinKey(query).split(' ').where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return false;
  final haystack = ' ${texts.map(latinKey).join(' ')}';
  return _allWordsStart(haystack, words);
}

final _pieces = RegExp(r'\S+|\s+');

/// [text] cut into pieces, each marked if it is a word that matches one of
/// [words] (from [queryWords]): for showing results with the matches
/// highlighted.
List<(String, bool)> highlight(String text, List<String> words, {required bool arabic, bool anywhere = false}) {
  final out = <(String, bool)>[];
  for (final m in _pieces.allMatches(text)) {
    final piece = m[0]!;
    final parts = (arabic ? arabicKey(piece) : latinKey(piece)).split(' ');
    final hit =
        piece.trim().isNotEmpty &&
        parts.any((p) => p.isNotEmpty && words.any((w) => anywhere ? p.contains(w) : p.startsWith(w)));
    if (out.isNotEmpty && out.last.$2 == hit && !hit) {
      out[out.length - 1] = (out.last.$1 + piece, false);
    } else {
      out.add((piece, hit));
    }
  }
  return out;
}
