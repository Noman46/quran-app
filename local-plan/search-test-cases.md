# Search — manual test cases (1.6.0)

Open search with 🔍 on the home screen (or in the reader for section 7).
APK: `build/app/outputs/flutter-apk/quran-1.6.0-search.apk`.

## 1. First use and the download (on the phone)

| Try | Expected |
|---|---|
| Open search the first time, then type `mercy` | Under "Verses", "Getting the Quran text for searching…" briefly, then results |
| Airplane mode, close and reopen the app, search `mercy` | Results still appear (the text is kept on the phone) |
| Fresh install with no internet, search `mercy` | "Could not get the Quran text" with Retry; surah names and references still work |

## 2. Surah names

| Type | Expected top result |
|---|---|
| `rahman` / `rehman` / `ar-rahman` | Ar-Rahmaan (55) |
| `baqra` / `bakara` / `baq` | Al-Baqara (2) |
| `kahaf` / `kahf` | Al-Kahf (18) |
| `yasin` | Yaseen (36) |
| `imran` | Aal-i-Imraan (3) |
| `ikhlas` / `fatihah` / `mulk` | Al-Ikhlaas / Al-Faatiha / Al-Mulk |
| `55` | Ar-Rahmaan |
| `the cow` / `opening` | Al-Baqara / Al-Faatiha |

## 3. Verse references

| Type | Expected |
|---|---|
| `2:255` | "Al-Baqara 2:255 · Go to the verse" opens the reader at 255; Ayat al-Kursi is also listed |
| `55 10-11` | "Open just these verses" shows only 10–11 |
| `kahf 10` / `kahf 1-10` | 18:10, or the first ten verses on their own |
| `al-baqarah 285-286` | The last two verses of Al-Baqara |
| `1:8` / `115:1` | No "Go to" (those verses don't exist) |

## 4. Words in the translation

| Type | Expected |
|---|---|
| `patien` | About 85 verses, "patience" and "patient" highlighted |
| `forgiv merc` | Verses with both words, in any order |
| `which of the favors` | Ar-Rahmaan's repeated verse (55:13…) near the top |
| `paradise rivers` | About 9 verses, starting 2:25 |
| `giving` | Words starting with "giving"; "(inside words)" only if none start with it |
| `patien`, look at 2:177 (a long verse) | Snippet starts with "…" so the highlighted word shows |
| `a` | Nothing (at least 2 letters needed) |
| `xqzv` | "Nothing found" |

## 5. Arabic (Arabic keyboard)

| Type | Expected |
|---|---|
| `الرحمن` | Ar-Rahmaan in Surahs, plus about 64 verses with the word highlighted |
| `الصبر` | About 69 verses (patience) |
| `رحيم` | Also finds الرحيم |

## 6. Special and saved verses

| Type | Expected |
|---|---|
| `kursi` | Ayat al-Kursi; tapping opens its page with the hadith |
| `sleep` | Passages singled out for reciting before sleep |
| Name of a saved My verses item | That item; tapping opens just those verses |

## 7. Inside the reader

| Do | Expected |
|---|---|
| Open Al-Baqara, 🔍, "In Al-Baqara", type `burden` | Only Al-Baqara verses; tapping one scrolls the same reader (one Back returns home) |
| Same scope, type `286` | "Go to" for 2:286 |
| Same, with "All surahs" | Whole-Quran results; a result in another surah opens that surah |

## 8. Feel and history

| Do | Expected |
|---|---|
| Type quickly | No lag; results follow typing |
| Scroll the results | Keyboard hides |
| Open a result, then Back | Back at the same results |
| Reopen search with nothing typed | Recent searches (✕ to remove, "Clear"), plus example searches |
| Search `allah` (more than 50 verses) | "Show more (… left)" at the bottom |

## Known limits

- Typo tolerance covers surah names only; translation words must match the
  translation's spelling (`favours` won't find `favors`).
- English translation only (no Bangla).
