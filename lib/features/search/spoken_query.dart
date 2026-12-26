import '../../data/models.dart';
import 'search_engine.dart';

const _units = {
  'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5, 'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10, //
  'eleven': 11, 'twelve': 12, 'thirteen': 13, 'fourteen': 14, 'fifteen': 15, 'sixteen': 16, 'seventeen': 17,
  'eighteen': 18, 'nineteen': 19,
};
const _tens = {
  'twenty': 20, 'thirty': 30, 'forty': 40, 'fifty': 50, 'sixty': 60, 'seventy': 70, 'eighty': 80, 'ninety': 90, //
};

/// Turns numbers in words up to 999 into digits: "two hundred fifty five"
/// into 255. Speech recognition writes small numbers as words.
String _digits(String text) {
  final out = <String>[];
  int? n;
  // What may still be added to n: below 100 after "hundred", below 10 after
  // "twenty", nothing after "five".
  var room = 0;
  void flush() {
    if (n != null) out.add('$n');
    n = null;
    room = 0;
  }

  for (final w in text.split(' ')) {
    final value = _units[w] ?? _tens[w];
    if (value != null) {
      if (n == null || value >= room) {
        flush();
        n = value;
      } else {
        n = n! + value;
      }
      room = _tens.containsKey(w) ? 10 : 0;
    } else if (w == 'hundred' && n != null && n! < 10) {
      n = n! * 100;
      room = 100;
    } else if (w == 'and' && room == 100) {
      continue;
    } else {
      flush();
      out.add(w);
    }
  }
  flush();
  return out.join(' ');
}

final _punctuation = RegExp(r'[.,!?؟،"“”]+(?=\s|$)');
final _command = RegExp(
  r'^(please |can you |play |open |read |recite |go to |search for |search |find |شغل |افتح |اقرأ )+',
);
final _surah = RegExp(r'^(the )?(surah|sura|surat|suratul|surah al|soorah|chapter|سورة|سوره) ');
final _verse = RegExp(
  r'\s*(?<=^|\s)(from |من )?(verses|verse|ayahs|ayah|ayat|aya|number|الآية|الاية|آية|اية|ايه|آيات)(?=\s*\d)\s*',
);
final _to = RegExp(r'(\d)\s*(?:to|through|until|till|الى|إلى)\s*(\d)');

/// What someone said, as it would be typed into the search: "Surah Kahf
/// verse one to ten" becomes "kahf 1-10", "chapter 2 verse 255" "2 255".
/// Words that name no surah or verse are kept as they were said.
String spokenQuery(String said, List<SurahInfo> surahs) {
  final plain = said.replaceAll(_punctuation, '').replaceAll(RegExp(r'\s+'), ' ').trim();
  var q = plain.toLowerCase().replaceAllMapped(RegExp('[٠-٩]'), (m) => '${m[0]!.codeUnitAt(0) - 0x0660}');
  q = q.replaceFirst(_command, '');
  final named = _surah.hasMatch(q);
  q = q.replaceFirst(_surah, '');
  final ref = _digits(q)
      .replaceAll(_verse, ' ')
      .replaceAllMapped(_to, (m) => '${m[1]}-${m[2]}')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (parseReference(ref, surahs) != null) return ref;
  if (named) return RegExp(r'^\d+$').hasMatch(ref) ? ref : q;
  if (spokenTarget(q, surahs) != null) return q;
  return plain;
}

/// The verses a spoken search clearly asks for, to play them right away: a
/// reference, or a whole surah by name. Null when it only has results.
VerseRef? spokenTarget(String query, List<SurahInfo> surahs) {
  final ref = parseReference(query, surahs);
  if (ref != null) return ref;
  final found = searchSurahs(surahs, query);
  if (found.isEmpty || surahScore(found.first, query) < _sure) return null;
  return (surah: found.first, from: 1, to: found.first.ayahCount);
}

/// The lowest score of a surah named outright, not just resembling.
const _sure = 350;
