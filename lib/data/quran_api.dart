import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import '../core/config.dart';
import 'models.dart';

class QuranApiException implements Exception {
  QuranApiException(this.message);
  final String message;
  @override
  String toString() => message;
}

class QuranApi {
  QuranApi([http.Client? client, this.directory]) : _client = client ?? http.Client();

  final http.Client _client;

  /// The folder to keep the text in (in a `text` folder inside it), so
  /// surahs opened once open again without a connection. Null keeps none.
  final Future<Directory> Function()? directory;

  /// The Bismillah by each reciter, fetched once.
  final _bismillah = <String, Future<Verse>>{};

  static List<String> _editions(String reciter) => [
    Config.arabicText,
    Config.translationText,
    reciter,
    Config.translationVoice,
  ];

  Future<List<SurahInfo>> fetchSurahs() => _load('/surah', (data) {
    final surahs = [for (final s in data as List) SurahInfo.fromJson(s as Map<String, dynamic>)];
    if (surahs.isEmpty) throw QuranApiException('The server sent no surahs');
    return surahs;
  });

  /// The verses of a surah in playing order. Every surah except Al-Fatihah
  /// (where the Bismillah is verse 1) and At-Tawbah (which has none) starts
  /// with the Bismillah as verse 0.
  Future<List<Verse>> fetchVerses(int surah, {String? reciter}) async {
    final r = reciter ?? Config.reciters.first.id;
    final verses = await _load('/surah/$surah/editions/${_editions(r).join(',')}', (data) => _parse(data, r));
    if (surah == 1 || surah == 9) return verses;

    // The API prepends the Bismillah to the text of verse 1, but the audio
    // of verse 1 does not include it.
    final first = verses.first;
    return [
      await _bismillahBy(r),
      Verse(
        number: first.number,
        arabic: stripBismillah(first.arabic),
        translation: first.translation,
        arabicAudio: first.arabicAudio,
        translationAudio: first.translationAudio,
      ),
      ...verses.skip(1),
    ];
  }

  Future<Verse> _bismillahBy(String reciter) async {
    try {
      return await (_bismillah[reciter] ??= _fetchBismillah(reciter));
    } on Object {
      _bismillah.remove(reciter); // Try again next time.
      rethrow;
    }
  }

  Future<Verse> _fetchBismillah(String reciter) =>
      _load('/ayah/1:1/editions/${_editions(reciter).join(',')}', (data) => _parseBismillah(data as List, reciter));

  static Verse _parseBismillah(List<dynamic> ayah, String reciter) {
    Map<String, dynamic> of(String id) => ayah.cast<Map<String, dynamic>>().firstWhere(
      (a) => (a['edition'] as Map)['identifier'] == id,
      orElse: () => throw QuranApiException('Missing edition $id'),
    );
    return Verse(
      number: 0,
      arabic: _clean(of(Config.arabicText)['text'] as String),
      translation: _clean(of(Config.translationText)['text'] as String),
      arabicAudio: of(reciter)['audio'] as String,
      translationAudio: of(Config.translationVoice)['audio'] as String,
    );
  }

  /// Combines the four editions into verses, refusing to return anything
  /// unless text and audio line up verse for verse.
  static List<Verse> _parse(dynamic data, String reciter) {
    final byId = <String, List<Map<String, dynamic>>>{
      for (final e in (data as List).cast<Map<String, dynamic>>())
        (e['edition'] as Map)['identifier'] as String: (e['ayahs'] as List).cast<Map<String, dynamic>>(),
    };
    final lists = [for (final id in _editions(reciter)) byId[id] ?? (throw QuranApiException('Missing edition $id'))];
    final [arabic, translation, recitation, voice] = lists;
    if (arabic.isEmpty || lists.any((l) => l.length != arabic.length)) {
      throw QuranApiException('Text and audio have different verse counts');
    }
    return [
      for (var i = 0; i < arabic.length; i++)
        if (lists.any((l) => l[i]['numberInSurah'] != arabic[i]['numberInSurah']))
          throw QuranApiException('Text and audio are out of step at verse ${i + 1}')
        else
          Verse(
            number: arabic[i]['numberInSurah'] as int,
            arabic: _clean(arabic[i]['text'] as String),
            translation: _clean(translation[i]['text'] as String),
            arabicAudio: recitation[i]['audio'] as String,
            translationAudio: voice[i]['audio'] as String,
          ),
    ];
  }

  /// Removes a leading Bismillah from the text of a first verse. Only the
  /// letters are compared: the vowel marks on it vary between surahs.
  static String stripBismillah(String text) {
    final words = text.split(' ');
    if (words.length > 4 && words.take(4).join(' ').replaceAll(_notLetters, '') == _bismillahLetters) {
      return words.sublist(4).join(' ');
    }
    return text;
  }

  static final _notLetters = RegExp(r'[^\u0621-\u064A\u0671 ]');
  static const _bismillahLetters =
      '\u0628\u0633\u0645 \u0671\u0644\u0644\u0647 \u0671\u0644\u0631\u062D\u0645\u0646 \u0671\u0644\u0631\u062D\u064A\u0645';

  // The API's Arabic text of 1:1 starts with a byte-order mark.
  static String _clean(String s) => s.replaceAll('\ufeff', '').trim();

  /// What [parse] makes of the data at [path]: from the copy on the device
  /// if there is a good one (the text does not change), else from the
  /// server, keeping a copy once it has parsed.
  Future<T> _load<T>(String path, T Function(dynamic data) parse) async {
    File? file;
    try {
      if (directory case final directory?) {
        final dir = Directory('${(await directory()).path}/text');
        await dir.create(recursive: true);
        file = File('${dir.path}/${path.substring(1).replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_')}.json');
        if (await file.exists()) return parse(jsonDecode(await file.readAsString()));
      }
    } on Object {
      // No usable copy: get it from the server.
    }
    final data = await _get(path);
    final result = parse(data);
    try {
      if (file != null) {
        final part = File('${file.path}.part');
        await part.writeAsString(jsonEncode(data), flush: true);
        await part.rename(file.path);
      }
    } on Object {
      // Not kept this time; it still works online.
    }
    return result;
  }

  /// The raw body of a whole edition, `/quran/<edition>` (a few MB), to be
  /// decoded off the main thread.
  Future<List<int>> fetchEdition(String edition) async {
    final http.Response res;
    try {
      res = await _client.get(Uri.parse('${Config.apiBase}/quran/$edition')).timeout(const Duration(seconds: 90));
    } on Exception {
      throw QuranApiException('Could not reach the server. Check your connection.');
    }
    if (res.statusCode != 200) throw QuranApiException('Server error (${res.statusCode})');
    return res.bodyBytes;
  }

  Future<dynamic> _get(String path) async {
    final http.Response res;
    try {
      res = await _client.get(Uri.parse('${Config.apiBase}$path')).timeout(const Duration(seconds: 30));
    } on Exception {
      throw QuranApiException('Could not reach the server. Check your connection.');
    }
    if (res.statusCode != 200) throw QuranApiException('Server error (${res.statusCode})');
    return (jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>)['data'];
  }
}
