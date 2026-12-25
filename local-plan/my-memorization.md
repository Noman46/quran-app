# My memorization

Status (2026-12-25): built in 1.5.0 with the defaults below (code in
`lib/features/my/`, tests in `test/my_memorization_test.dart`). Memorizing now
lists surahs only; special passages count toward their surah. Two ideas, combined into
one section at the top of the home screen.

## Idea 1 — My verses (custom saved passages)

Save the verses you love as your own item to listen to and memorize, e.g.
Ar-Rahman 55:10–11.

- **Save:** in any surah, ⋮ on a verse → "Save to My verses" → choose the range
  (From / To) and a name (filled in, e.g. "Ar-Rahman 10–11"), plus an optional
  personal note (why it matters to you).
- **Use:** opens just those verses, like a special passage: Play recites them
  and stops; Memorize is preset to the range (rounds, then stop); Practise and
  Check my tajweed as usual.
- **Manage:** rename, edit note, change range, delete.
- **Progress** is shared with the surah (memorizing 55:10–11 here counts in
  Ar-Rahman too).

## Idea 2 — Memorizing now (easy access)

Open the app → My memorization → only the surahs you are memorizing now →
tap one and continue where you are.

- Lists the surahs and special passages in progress, with progress
  (e.g. "Al-Mulk · 12 / 30 memorized"), most recently worked on first.
- Tapping opens at the **first verse not yet memorized**.
- A surah leaves the list when fully memorized (moves to "Done"), or when you
  remove it.

## The combined section: "My memorization" (home screen, top)

1. **Memorizing now** — automatic list (Idea 2).
2. **My verses** — your saved items (Idea 1).
3. **Done** (collapsed) — finished surahs/passages, for revision.

## Proposed defaults (confirm before building)

- One range per My verses item (several ranges in one item = later).
- "My memorization" is its own home card/section, not inside Special verses.
- Personal note on each item: yes.
- "Memorizing now" fills itself **automatically** (when a verse is marked
  learning or a memorize block starts), with a way to remove an item.
  Alternative: add surahs by hand.

## Implementation notes

Most pieces exist from Special verses:

- `ReaderScreen(surah, only: (first, last), title)` shows only a range.
- `PlaybackController.playPassage(...)` plays a range once and stops;
  `memorize(..., stopAtEnd: true)` stops after the last round.
- `showMemorizeSheet(..., within: range)` limits the sheet to the range.
- `progressProvider` + `.ofVerses(surah, first, last)` count a range's progress.

New:

- Storage in `LocalStore` (shared_preferences): saved items (id, surah, from,
  to, name, note, created) as JSON; last-activity time per surah/passage;
  removed-from-"now" list.
- Record activity when progress changes (`ProgressController.set`) and when a
  memorize block starts.
- "Save to My verses" action on the verse tile in the reader.
- Reader: open at the first non-memorized verse when launched from
  "Memorizing now".
- Tests for the saved-items store and the "now / done" grouping.
