class SurahInfo {
  const SurahInfo({
    required this.number,
    required this.arabicName,
    required this.englishName,
    required this.meaning,
    required this.ayahCount,
  });

  final int number;
  final String arabicName;
  final String englishName;
  final String meaning;
  final int ayahCount;

  factory SurahInfo.fromJson(Map<String, dynamic> j) => SurahInfo(
        number: j['number'] as int,
        arabicName: j['name'] as String,
        englishName: j['englishName'] as String,
        meaning: j['englishNameTranslation'] as String,
        ayahCount: j['numberOfAyahs'] as int,
      );
}

/// One playable unit: a verse's Arabic and translation, each with its audio.
class Verse {
  const Verse({
    required this.number,
    required this.arabic,
    required this.translation,
    required this.arabicAudio,
    required this.translationAudio,
  });

  /// Verse number within the surah. 0 is the opening Bismillah, which is
  /// recited before a surah but is not one of its numbered verses.
  final int number;
  final String arabic;
  final String translation;
  final String arabicAudio;
  final String translationAudio;

  bool get isBismillah => number == 0;
}

/// How far a verse has been memorized. A verse with no status has not been
/// started.
enum MemoryStatus { learning, memorized }
