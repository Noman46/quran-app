import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// Settings and the last listening position, kept on the device.
class LocalStore {
  LocalStore(this._prefs);
  final SharedPreferences _prefs;

  int? get lastSurah => _prefs.getInt('lastSurah');
  int get lastVerse => _prefs.getInt('lastVerse') ?? 0;
  void saveLast(int surah, int verse) {
    _prefs.setInt('lastSurah', surah);
    _prefs.setInt('lastVerse', verse);
  }

  double get speed => _prefs.getDouble('speed') ?? 1.0;
  set speed(double v) => _prefs.setDouble('speed', v);

  bool get translationOn => _prefs.getBool('translationOn') ?? true;
  set translationOn(bool v) => _prefs.setBool('translationOn', v);

  /// Whether the translation is read aloud while memorizing a block. Off by
  /// default: memorizing is about the Arabic.
  bool get blockTranslation => _prefs.getBool('blockTranslation') ?? false;
  set blockTranslation(bool v) => _prefs.setBool('blockTranslation', v);

  /// How many times each verse's Arabic is recited: 1 is no repeat, 0 is
  /// without end.
  int get repeatCount => _prefs.getInt('repeatCount') ?? 1;
  set repeatCount(int v) => _prefs.setInt('repeatCount', v);

  /// How many rounds a block of verses being memorized is played: 0 is
  /// without end.
  int get blockRepeat => _prefs.getInt('blockRepeat') ?? 3;
  set blockRepeat(int v) => _prefs.setInt('blockRepeat', v);

  /// Address of the tajweed check service, if set by hand.
  String? get tajweedServer => _prefs.getString('tajweedServer');
  set tajweedServer(String? v) =>
      v == null || v.isEmpty ? _prefs.remove('tajweedServer') : _prefs.setString('tajweedServer', v);

  String? get reciter => _prefs.getString('reciter');
  set reciter(String v) => _prefs.setString('reciter', v);

  /// Memorization progress of a surah: verse number to status. Stored as
  /// "1:m,2:l" (m memorized, l learning).
  Map<int, MemoryStatus> progress(int surah) {
    final raw = _prefs.getString('progress.$surah');
    if (raw == null || raw.isEmpty) return {};
    return {
      for (final entry in raw.split(','))
        if (entry.split(':') case [final verse, final code] when int.tryParse(verse) != null)
          int.parse(verse): code == 'm' ? MemoryStatus.memorized : MemoryStatus.learning,
    };
  }

  void saveProgress(int surah, Map<int, MemoryStatus> verses) {
    if (verses.isEmpty) {
      _prefs.remove('progress.$surah');
      return;
    }
    _prefs.setString(
      'progress.$surah',
      [for (final e in verses.entries) '${e.key}:${e.value == MemoryStatus.memorized ? 'm' : 'l'}'].join(','),
    );
  }

  /// Saved "My verses" items, as a JSON list.
  List<Map<String, dynamic>> get myVerses {
    final raw = _prefs.getString('myVerses');
    if (raw == null || raw.isEmpty) return [];
    return (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
  }

  set myVerses(List<Map<String, dynamic>> v) => _prefs.setString('myVerses', jsonEncode(v));

  /// When each surah was last worked on (milliseconds since epoch).
  Map<int, int> get activity {
    final raw = _prefs.getString('activity');
    if (raw == null || raw.isEmpty) return {};
    return {for (final e in (jsonDecode(raw) as Map<String, dynamic>).entries) int.parse(e.key): e.value as int};
  }

  set activity(Map<int, int> v) =>
      _prefs.setString('activity', jsonEncode({for (final e in v.entries) '${e.key}': e.value}));

  /// Surahs downloaded to listen to offline, as a JSON list.
  List<Map<String, dynamic>> get downloads {
    final raw = _prefs.getString('downloads');
    if (raw == null || raw.isEmpty) return [];
    return (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
  }

  set downloads(List<Map<String, dynamic>> v) => _prefs.setString('downloads', jsonEncode(v));

  /// Recent searches, newest first.
  List<String> get recentSearches => _prefs.getStringList('recentSearches') ?? [];
  set recentSearches(List<String> v) => _prefs.setStringList('recentSearches', v);

  /// Surahs taken off "Memorizing now" by hand.
  Set<int> get hiddenNow => {...?_prefs.getStringList('hiddenNow')?.map(int.parse)};
  set hiddenNow(Set<int> v) => _prefs.setStringList('hiddenNow', [for (final s in v) '$s']);
}
