# Quran

Plays the Quran verse by verse: the Arabic recitation, then the translation
read aloud straight after.

    Arabic verse 1 → translation verse 1 → Arabic verse 2 → translation verse 2 → …

Choose from 17 reciters (Mishary Alafasy by default); the translation voice
is Saheeh International in English, read by Ibrahim Walk.

## What it does

- Lists all 114 surahs and opens any of them.
- Highlights the verse being played, and which half of it (Arabic or
  translation), and scrolls to keep it in view.
- Tap a verse to play from there. Previous, next and playback speed.
- Repeat: recite each verse's Arabic 2, 3, 5, 7, 10 or 20 times, or without
  end, before its translation is read once.
- Change reciter from the voice button in the top bar, even while playing.
- Memorize (cap button in the reader): pick verses, e.g. 5–10, how many times
  each verse's Arabic is recited, and how many rounds of the whole block
  (or ∞). After the last round it plays on from the next verse and offers
  to mark the block memorized.
- Practise (under each verse): record yourself, play the reciter, yourself, or
  both; send the recording to your teacher; **Check my tajweed** marks each
  word with an automatic check. The checker (`tajweed_server/`) runs online
  on Render's free plan at https://tajweed-checker.onrender.com — see its
  README.
- Special verses (card on the home screen): the ayat and surahs that
  authentic hadith single out — Ayat al-Kursi, the end of al-Baqarah, the
  first ten of al-Kahf, al-Mulk, al-Ikhlas and more, and four Quranic
  supplications. Each shows its hadith (translation, Arabic, narrator, grade,
  sunnah.com link) and opens just its verses to listen to and memorize; a
  passage plays on its own and stops. Disputed reports appear only with their
  status. The data (`assets/special/passages.json`) is generated from the
  report in `local-plan/` by `python3 tool/special_passages.py`.
- Pre-loading: while a verse plays, it and the next 5 (Arabic and English)
  download ahead, so playback does not wait on a weak connection. Played
  verses stay on the device for replaying, up to 1 GB, oldest removed first
  (`lib/player/audio_cache.dart`, see `local-plan/offline-audio.md`).
- Downloads: the button beside "English voice" in a surah downloads its
  Arabic (in the chosen reciter) and English audio, with the size shown
  first; it then opens and plays without a connection. The Downloads screen
  (home screen) shows the space used and deletes downloads. They count
  toward the 1 GB, but are never removed by themselves. The text of every
  surah opened is kept too (`lib/features/downloads/`).
- Headphone and lock-screen buttons: next and previous move by verse, and on
  from the last verse to the next surah; three quick presses change the surah
  from anywhere (`lib/player/media_buttons.dart`).
- Voice search: the mic in the search, in English or Arabic, through the
  phone's own speech recognition. On Android the voice button of a headset can
  open it too, and then plays the surah or verse asked for
  (`lib/features/search/voice_sheet.dart`, `VoiceCommandActivity.kt`).
- Search (🔍 on the home screen and in the reader), as you type: surah
  names in any spelling or with small typos (rehman, baqra, kahaf), numbers
  and meanings; verse references (2:255, 55 10-11, kahf 1-10); special and
  saved verses; and words of the translation (partial words, any order) or
  the Arabic (without vowel marks). Matches are highlighted; in the reader
  it can search just that surah. The text for searching verses (about 3 MB)
  is downloaded on first use and kept, so search then works offline.
- My memorization (card on the home screen): **Memorizing now** lists the
  surahs you are working on, most recent first, and opens each at the first
  verse not yet memorized; **My verses** keeps the verses you save with the
  bookmark under any verse (range, name, note), each opening just those
  verses; **Done** holds fully memorized surahs.
- Progress: mark each verse "learning" or "memorized" (button under the
  verse, or the ⋮ menu for the whole surah); the surah list shows
  "Memorized 18 / 30".
- "English voice" switches the spoken translation off, leaving the Arabic only.
- Keeps playing with the screen off, with lock-screen controls.
- Remembers where you stopped and offers to continue from there.

## Run it

    flutter run

    flutter test
    flutter analyze

## Where the content comes from

Nothing is bundled: text and audio are fetched from
[alquran.cloud](https://alquran.cloud) when a surah is opened, and the audio
is streamed. The edition identifiers are in `lib/core/config.dart`.

| What | Source | alquran.cloud edition |
| --- | --- | --- |
| Arabic text | Tanzil.net (Uthmani) | `quran-uthmani` |
| Recitation | Mishary Alafasy | `ar.alafasy` |
| Translation text | Saheeh International | `en.sahih` |
| Translation audio | Ibrahim Walk | `en.walk` |
| Quran font | Amiri Quran (SIL Open Font License) | bundled in `assets/fonts` |

These sources are free for a free, non-commercial app with credit. The
credits are shown at the end of every surah. A paid app or one with adverts
needs written permission from the reciters and translators first.

## How playback works

A surah is loaded as one gapless playlist with two tracks per verse (Arabic,
then translation), so the track index gives both the verse and which half is
playing. See `lib/player/playback_controller.dart`.

Every surah except Al-Fatihah and At-Tawbah starts with the Bismillah as
"verse 0". The API prepends it to the text of verse 1 but leaves it out of
verse 1's audio, so `lib/data/quran_api.dart` moves it into its own entry
with its own audio. The same file refuses to return a surah unless the text
and audio line up verse for verse.
