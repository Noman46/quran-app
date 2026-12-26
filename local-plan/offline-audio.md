# Offline audio — storage and pre-loading

Status (2026-12-26): pre-loading and the 1 GB cache (1.7.0) and downloading
surahs for offline (1.8.0) are built.

## Measured sizes (sampled 250 verses across the Quran, 2026-12-25)

- Alafasy Arabic, 128 kbps (default): ~1.6 GB whole Quran (~266 KB a verse)
- Alafasy Arabic, 64 kbps: ~0.8 GB
- English voice (Ibrahim Walk): ~0.5 GB (~81 KB a verse)
- Whole Quran with Alafasy + English: ~2.1 GB (~1.3 GB at 64 kbps)
- Al-Husary: ~2.3 GB Arabic; Al-Husary (Mujawwad): ~3.3 GB Arabic
- 64 kbps exists only for some reciters (not Parhizgar, for example)
- Estimates: Al-Baqarah ~170 MB, Juz 'Amma ~70 MB, Al-Mulk ~10 MB (with English)

## Built (1.7.0)

- Limit: 1 GB of verse audio on the device (`Config.audioCacheLimit`).
- While playing, the verse playing and the next 5 (`Config.prefetchVerses`),
  Arabic and English, download ahead, 3 at a time, in play order (wrapping
  round a memorize block that loops).
- Played and pre-loaded verses stay; over 1 GB the least recently played go
  first (down to 90%), never the ones about to play.
- Every track resolves when the player asks for it (`CachedAudioSource`):
  from the device if there or being downloaded, else streamed from the
  server as before. So verses pre-loaded after the playlist was built still
  play from the device, and iOS preparing the whole playlist does not start
  hundreds of downloads.
- Files: `Application Support/audio/<bitrate>_<edition>_<n>.mp3`.
- Code: `lib/player/audio_cache.dart`; tests: `test/audio_cache_test.dart`.

## Built (1.8.0): downloads for offline

- Per surah, chosen reciter, English always included; size estimated from a
  spread of its files (Al-Baqarah by Parhizgar: 74 MB estimated, 83 MB real).
- Files live in the same folder as the pre-load cache but are pinned, so they
  are never removed to make room. One 1 GB limit covers both; a download that
  would not fit is refused.
- One surah downloads at a time, the app must stay open; trying again carries
  on from the files already there.
- The surah list and the text of opened surahs are kept in
  `Application Support/text/`, else nothing would open offline.
- Code: `lib/features/downloads/`; tests: `test/downloads_test.dart`.

## Left out

- "Download all": the whole Quran does not fit in 1 GB (~2.1 GB with Alafasy).
- Downloading with the app closed; smaller 64 kbps files.
