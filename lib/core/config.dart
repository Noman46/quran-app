/// A reciter of the Arabic, as an alquran.cloud audio edition.
typedef Reciter = ({String id, String name});

/// Content sources. All text and audio is fetched from alquran.cloud at
/// runtime; nothing is bundled in the app.
abstract final class Config {
  static const apiBase = 'https://api.alquran.cloud/v1';

  // alquran.cloud edition identifiers.
  static const arabicText = 'quran-uthmani';
  static const translationText = 'en.sahih';
  static const translationVoice = 'en.walk';

  /// Most verse audio kept on the device (1 GB).
  static const audioCacheLimit = 1024 * 1024 * 1024;

  /// How many verses after the one playing are downloaded ahead.
  static const prefetchVerses = 5;

  /// The Arabic without vowel marks, for search only.
  static const searchArabicText = 'quran-simple-clean';

  /// The verse-by-verse Arabic recitations the app offers. The first is the
  /// default.
  static const reciters = <Reciter>[
    (id: 'ar.alafasy', name: 'Mishary Alafasy'),
    (id: 'ar.abdulsamad', name: 'Abdul Basit Abdul Samad'),
    (id: 'ar.abdurrahmaansudais', name: 'Abdurrahmaan As-Sudais'),
    (id: 'ar.saoodshuraym', name: 'Saood Ash-Shuraym'),
    (id: 'ar.mahermuaiqly', name: 'Maher Al Muaiqly'),
    (id: 'ar.husary', name: 'Mahmoud Khalil Al-Husary'),
    (id: 'ar.husarymujawwad', name: 'Al-Husary (Mujawwad)'),
    (id: 'ar.shaatree', name: 'Abu Bakr Ash-Shaatree'),
    (id: 'ar.ahmedajamy', name: 'Ahmed ibn Ali al-Ajamy'),
    (id: 'ar.hudhaify', name: 'Ali Al-Hudhaify'),
    (id: 'ar.abdullahbasfar', name: 'Abdullah Basfar'),
    (id: 'ar.hanirifai', name: 'Hani Ar-Rifai'),
    (id: 'ar.muhammadayyoub', name: 'Muhammad Ayyoub'),
    (id: 'ar.muhammadjibreel', name: 'Muhammad Jibreel'),
    (id: 'ar.ibrahimakhbar', name: 'Ibrahim Al-Akhdar'),
    (id: 'ar.aymanswoaid', name: 'Ayman Sowaid'),
    (id: 'ar.parhizgar', name: 'Shahriar Parhizgar'),
  ];

  static Reciter reciter(String? id) => reciters.firstWhere((r) => r.id == id, orElse: () => reciters.first);

  // Names shown in the credits and on the lock screen.
  static const translationName = 'Saheeh International';
  static const translationVoiceName = 'Ibrahim Walk';
  static const translationLanguage = 'English';
}
