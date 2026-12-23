# Memorization features

Ideas for making the app useful for memorizing (hifz) surahs.

Status: 1, 2 and 5 are being built first.

## Most useful for memorizing

1. **Repeat a range of verses** *(building)*. Choose "verses 5–10" and loop
   that block, either a set number of times or forever. Most memorizing
   happens in small blocks, not single verses. It's the natural next step
   after the single-verse repeat the app has now.

2. **Repeat each verse, then the block** *(building)*. For example: each verse
   ×5, then the whole block ×3, then move on. This is a common method for
   joining new verses together (sometimes called "linking"). It builds
   directly on the existing repeat logic.

3. **Pause after each verse for you to repeat it.** The reciter says the
   verse, then there's a silence, either fixed or as long as the verse
   itself, so you can recite it back. This changes passive listening into
   practice.

4. **Hide the text.** Blur or hide the Arabic so you can test yourself: tap
   to reveal a verse, or show only its first word as a hint. Best together
   with a "hide translation" option.

5. **Mark progress** *(building)*. Mark verses or surahs as "memorized" or
   "learning" and see your progress per surah, for example
   "Al-Mulk: 18 / 30".

## Helpful next

6. **Review reminders.** Memorized surahs come back for review at growing
   intervals (1 day, 3 days, a week and so on), with a daily list of what to
   revise. This is spaced repetition, and it stops old surahs fading.

7. **Offline download.** Save a surah's audio for the chosen reciter, so
   repeating works without internet and doesn't use data on every loop.

8. **Sleep timer.** Stop after N minutes or at the end of the surah, for
   listening at night.

9. **Slower speeds.** Add 0.5× for learning tricky words.

## Later, larger pieces

10. **Word-by-word.** Tap a word to hear it and see its meaning (the API has
    word-level data).

11. **Record and compare.** Record yourself reciting a verse and play it back
    next to the reciter. Three levels, by who checks the recitation:
    - **Level 1 — you compare it yourself** *(built)*. Record a verse, play
      the reciter, yourself, or both one after the other. You judge by ear.
      "Send to my teacher" shares the recording (e.g. WhatsApp). Needs the
      microphone permission; recordings stay on the phone.
    - **Level 2 — the app checks your words.** Speech recognition trained on
      Quran recitation (e.g. community Whisper fine-tunes) turns your
      recitation into text; compare it word by word with the verse and mark
      missed or wrong words. Good for memorization mistakes, not for fine
      pronunciation. Weeks of work; choose and test a model first. On-device
      (private, offline, bigger app) or on a small server.
    - **Level 3 — pronunciation and tajweed** (makharij, madd, ghunnah,
      qalqalah). *(Built as a practice aid: "Check my tajweed" uses the free
      Tajweed v2 model — Hisnlabs/tajweed-v2, Apache-2.0 — run by
      tajweed_server/ on a computer for now; to do: host it online.)* Research-level; a "similarity score" against the reciter's
      audio is misleading (voice, pitch and speed differ). A qualified
      teacher remains the reliable judge.

12. **Juz 30 starter path.** A suggested order for beginners (An-Nas back to
    An-Naba).

## Suggested grouping

Items 1, 2 and 3 together make a "Memorize mode" in the player: pick a range,
a count for each verse, a count for the block, and a gap for you to recite.
Then 4 and 5.

## Already in the app

- 17 reciters, switchable while playing.
- Repeat each verse's Arabic 2–20 times or ∞, then the translation once.
- Plays with the screen off, with lock-screen controls.
- Remembers where you stopped.
