import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../core/config.dart';
import '../../core/progress.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../player/playback_controller.dart';
import '../downloads/download_sheet.dart';
import '../memorize/memorize_sheet.dart';
import '../my/my_verses_dialog.dart';
import '../practice/practice_sheet.dart';
import '../practice/recordings.dart';
import '../reciters/reciter_picker.dart';
import '../search/search_screen.dart';
import '../surahs/surah_list_screen.dart' show LoadError;

/// Verse numbers, both ends included.
typedef VerseSpan = ({int first, int last});

/// The verses of one surah, following the audio; or, with [only], just those
/// verses (a special passage), which play on their own and then stop.
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.surah, this.only, this.title, this.initialVerse, this.atVerse});
  final SurahInfo surah;
  final VerseSpan? only;

  /// The verse number to open at, unless the player is already on this
  /// surah (or passage).
  final int? initialVerse;

  /// The verse number to open at in any case, e.g. a search result.
  final int? atVerse;

  /// The app bar title instead of the surah's name.
  final String? title;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  final _scroll = ItemScrollController();

  SurahInfo get _surah => widget.surah;

  /// The passage shown, as indexes into the surah's verses; null for the
  /// whole surah. A passage from verse 1 includes the Bismillah before it.
  VerseRange? _passage(List<Verse> verses) {
    final only = widget.only;
    if (only == null) return null;
    var start = verses.indexWhere((v) => v.number == only.first);
    final end = verses.lastIndexWhere((v) => v.number == only.last);
    if (start < 0 || end < start) return null;
    if (only.first == 1 && start > 0 && verses[start - 1].isBismillah) start--;
    return (start: start, end: end);
  }

  /// The verse to open at: the one playing, else [ReaderScreen.initialVerse],
  /// else where listening stopped.
  int _startIndex(List<Verse> verses) {
    final s = ref.read(playbackProvider);
    final passage = _passage(verses);
    final initial = widget.initialVerse == null ? -1 : verses.indexWhere((v) => v.number == widget.initialVerse);
    final at = widget.atVerse == null ? -1 : verses.indexWhere((v) => v.number == widget.atVerse);
    if (at >= 0 && (passage == null || (at >= passage.start && at <= passage.end))) return at;
    if (passage != null) {
      final here = s.surah?.number == _surah.number && s.verseIndex >= passage.start && s.verseIndex <= passage.end;
      if (here) return s.verseIndex;
      return initial >= passage.start && initial <= passage.end ? initial : passage.start;
    }
    if (s.surah?.number == _surah.number) return s.verseIndex;
    if (initial >= 0) return initial;
    if (s.last?.surah != _surah.number) return 0;
    final i = verses.indexWhere((v) => v.number == s.last!.verse);
    return i < 0 ? 0 : i;
  }

  /// Scrolls to verse number [verse].
  void _showVerse(int verse) {
    final verses = ref.read(versesProvider(_surah.number)).value;
    final i = verses?.indexWhere((v) => v.number == verse) ?? -1;
    if (i >= 0 && _scroll.isAttached) _scroll.scrollTo(index: i, duration: const Duration(milliseconds: 400));
  }

  @override
  Widget build(BuildContext context) {
    final verses = ref.watch(versesProvider(_surah.number));

    // Keep the verse being played in view.
    ref.listen(playbackProvider.select((s) => s.surah?.number == _surah.number ? s.verseIndex : null), (_, index) {
      final passage = verses.value == null ? null : _passage(verses.value!);
      if (passage != null && index != null) {
        index = index >= passage.start && index <= passage.end ? index - passage.start : null;
      }
      if (index != null && _scroll.isAttached) {
        _scroll.scrollTo(index: index, duration: const Duration(milliseconds: 350));
      }
    });

    // Offer to mark a block as memorized once all its rounds are played.
    ref.listen(playbackProvider.select((s) => s.finished), (_, done) {
      if (done == null || done.surah != _surah.number) return;
      final verses = [for (var v = done.firstVerse; v <= done.lastVerse; v++) v];
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Finished ${versesLabel(done.firstVerse, done.lastVerse)}'),
          duration: const Duration(seconds: 8),
          action: SnackBarAction(
            label: 'Mark memorized',
            onPressed: () => ref.read(progressProvider.notifier).set(_surah.number, verses, MemoryStatus.memorized),
          ),
        ),
      );
    });

    final only = widget.only;
    final progress = only == null
        ? ref.watch(progressProvider).of(_surah.number)
        : ref.watch(progressProvider).ofVerses(_surah.number, only.first, only.last);
    final total = only == null ? _surah.ayahCount : only.last - only.first + 1;
    final loaded = verses.value;
    final passage = loaded == null ? null : _passage(loaded);
    final verseNumbers = only == null
        ? [for (var v = 1; v <= _surah.ayahCount; v++) v]
        : [for (var v = only.first; v <= only.last; v++) v];

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(widget.title ?? _surah.englishName),
            Text(
              progress.memorized + progress.learning == 0
                  ? (only == null ? _surah.meaning : '${_surah.englishName} · ${_span(only)}')
                  : 'Memorized ${progress.memorized} / $total'
                        '${progress.learning > 0 ? ' · learning ${progress.learning}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Search',
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => SearchScreen(
                  within: _surah,
                  // A passage shows only some verses: open others apart.
                  onOpenHere: only == null ? _showVerse : null,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Memorize verses',
            icon: const Icon(Icons.school_outlined),
            onPressed: loaded == null
                ? null
                : () => showMemorizeSheet(context, _surah, loaded, from: _startIndex(loaded), within: passage),
          ),
          const ReciterButton(),
          PopupMenuButton<MemoryStatus?>(
            tooltip: 'Progress',
            onSelected: (status) => ref.read(progressProvider.notifier).set(_surah.number, verseNumbers, status),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: MemoryStatus.memorized,
                child: Text(only == null ? 'Mark whole surah memorized' : 'Mark these verses memorized'),
              ),
              PopupMenuItem(
                value: MemoryStatus.learning,
                child: Text(only == null ? 'Mark whole surah learning' : 'Mark these verses learning'),
              ),
              const PopupMenuItem(value: null, child: Text('Clear progress')),
            ],
          ),
        ],
      ),
      body: switch (verses) {
        // Changing reciter refetches the verses: keep showing them meanwhile.
        AsyncValue(:final value?, hasError: false) => Column(
          children: [
            Expanded(
              child: _VerseList(_surah, value, _scroll, passage: _passage(value), initialIndex: _startIndex(value)),
            ),
            _PlayerBar(_surah, value, passage: _passage(value), startIndex: () => _startIndex(value)),
          ],
        ),
        AsyncError(:final error) => LoadError('$error', onRetry: () => ref.invalidate(versesProvider(_surah.number))),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

String _span(VerseSpan s) => s.first == s.last ? 'verse ${s.first}' : 'verses ${s.first}–${s.last}';

/// Whether the player is on [passage] of [surah]: listening to it, or
/// memorizing a block inside it.
bool _onPassage(PlaybackState s, SurahInfo surah, VerseRange passage) =>
    s.surah?.number == surah.number &&
    s.range != null &&
    s.range!.start >= passage.start &&
    s.range!.end <= passage.end;

class _VerseList extends ConsumerWidget {
  const _VerseList(this.surah, this.verses, this.scroll, {required this.passage, required this.initialIndex});
  final SurahInfo surah;
  final List<Verse> verses;
  final ItemScrollController scroll;

  /// The passage shown, or null for the whole surah.
  final VerseRange? passage;

  /// The verse index to open at.
  final int initialIndex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(playbackProvider.select((s) => s.surah?.number == surah.number));
    final current = ref.watch(playbackProvider.select((s) => s.verseIndex));
    final inTranslation = ref.watch(playbackProvider.select((s) => s.inTranslation));
    final range = ref.watch(playbackProvider.select((s) => s.range));
    final progress = ref.watch(progressProvider.select((p) => p[surah.number])) ?? const {};
    final recorded = ref.watch(recordingsProvider).value ?? const {};
    final first = passage?.start ?? 0;
    final count = passage == null ? verses.length : passage!.end - passage!.start + 1;
    final player = ref.read(playbackProvider.notifier);

    return ScrollablePositionedList.builder(
      itemScrollController: scroll,
      initialScrollIndex: initialIndex - first,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: count + 1,
      itemBuilder: (context, row) {
        if (row == count) return const _Credits();
        final i = first + row;
        final isCurrent = active && i == current;
        final v = verses[i];
        return _VerseTile(
          v,
          // Which half of the verse is being read aloud, if either.
          speaking: isCurrent ? (inTranslation ? _Part.translation : _Part.arabic) : null,
          inBlock: active && range != null && i >= range.start && i <= range.end,
          status: progress[v.number],
          recorded: recorded.contains(recordingKey(surah.number, v.number)),
          onTap: () {
            final p = passage;
            if (p == null) {
              player.start(surah, verses, i);
            } else if (_onPassage(ref.read(playbackProvider), surah, p) && ref.read(playbackProvider).inRange(i)) {
              player.jumpTo(i);
            } else {
              player.playPassage(surah, verses, p.start, p.end, from: i);
            }
          },
          onPractise: () => showPracticeSheet(context, ref, surah, v),
          onSave: () => showMyVersesDialog(context, ref, surah, verse: v.number),
          onStatusTap: () => ref.read(progressProvider.notifier).cycle(surah.number, v.number),
        );
      },
    );
  }
}

enum _Part { arabic, translation }

class _VerseTile extends StatelessWidget {
  const _VerseTile(
    this.verse, {
    required this.speaking,
    required this.inBlock,
    required this.status,
    required this.recorded,
    required this.onTap,
    required this.onPractise,
    required this.onSave,
    required this.onStatusTap,
  });
  final Verse verse;
  final _Part? speaking;

  /// Whether the verse is in the block being memorized.
  final bool inBlock;
  final MemoryStatus? status;

  /// Whether you have recorded yourself reciting this verse.
  final bool recorded;
  final VoidCallback onTap;
  final VoidCallback onPractise;
  final VoidCallback onSave;
  final VoidCallback onStatusTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final current = speaking != null;
    Color colorFor(_Part part) => speaking == part ? scheme.primary : scheme.onSurface;

    return Semantics(
      selected: current,
      child: InkWell(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: BoxDecoration(
            color: current ? scheme.primary.withValues(alpha: 0.08) : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: inBlock ? scheme.primary.withValues(alpha: 0.35) : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                verse.isBismillah ? verse.arabic : '${verse.arabic} \u06DD${_arabicDigits(verse.number)}',
                textDirection: TextDirection.rtl,
                textAlign: verse.isBismillah ? TextAlign.center : TextAlign.start,
                style: TextStyle(
                  fontFamily: Fonts.arabic,
                  fontSize: 27,
                  height: 2.1,
                  // Letter spacing would break the joins between Arabic letters.
                  letterSpacing: 0,
                  color: colorFor(_Part.arabic),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                verse.isBismillah ? verse.translation : '${verse.number}. ${verse.translation}',
                textAlign: verse.isBismillah ? TextAlign.center : TextAlign.start,
                style: theme.textTheme.bodyLarge?.copyWith(color: colorFor(_Part.translation)),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: recorded ? scheme.primary : scheme.onSurfaceVariant,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    icon: Icon(recorded ? Icons.mic : Icons.mic_none, size: 18),
                    label: const Text('Practise'),
                    onPressed: onPractise,
                  ),
                  if (!verse.isBismillah) ...[
                    IconButton(
                      tooltip: 'Save to My verses',
                      visualDensity: VisualDensity.compact,
                      color: scheme.onSurfaceVariant,
                      icon: const Icon(Icons.bookmark_add_outlined, size: 20),
                      onPressed: onSave,
                    ),
                    _StatusButton(status, onPressed: onStatusTap),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _arabicDigits(int n) => String.fromCharCodes('$n'.codeUnits.map((c) => c - 0x30 + 0x0660));
}

/// Shows a verse's memorization status; tapping moves it on.
class _StatusButton extends StatelessWidget {
  const _StatusButton(this.status, {required this.onPressed});
  final MemoryStatus? status;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (label, icon, color) = switch (status) {
      null => ('Not started', Icons.radio_button_unchecked, scheme.onSurfaceVariant),
      MemoryStatus.learning => ('Learning', Icons.timelapse, scheme.tertiary),
      MemoryStatus.memorized => ('Memorized', Icons.check_circle, scheme.primary),
    };
    return TextButton.icon(
      style: TextButton.styleFrom(
        foregroundColor: color,
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      icon: Icon(icon, size: 18),
      label: Text(label),
      onPressed: onPressed,
    );
  }
}

class _Credits extends ConsumerWidget {
  const _Credits();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
      child: Text(
        'Recitation: ${ref.watch(reciterProvider).name}\n'
        'Translation: ${Config.translationName}, read by ${Config.translationVoiceName}\n'
        'Arabic text: Tanzil.net · Text and audio served by alquran.cloud',
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

class _PlayerBar extends ConsumerWidget {
  const _PlayerBar(this.surah, this.verses, {required this.passage, required this.startIndex});
  final SurahInfo surah;
  final List<Verse> verses;

  /// The passage shown, or null for the whole surah.
  final VerseRange? passage;
  final int Function() startIndex;

  static const _speeds = [0.75, 1.0, 1.25, 1.5];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final s = ref.watch(playbackProvider);
    final player = ref.read(playbackProvider.notifier);
    // The player may hold a different surah than the one being read, or,
    // for a passage, the same surah outside the passage.
    final p = passage;
    final active = p == null ? s.surah?.number == surah.number : _onPassage(s, surah, p);
    final playing = active && s.playing;
    final verse = active ? s.verse : null;
    final reciter = ref.watch(reciterProvider);

    final String status;
    if (active && s.error != null) {
      status = s.error!;
    } else if (verse == null) {
      final count = p == null
          ? surah.ayahCount
          : [for (var i = p.start; i <= p.end; i++) verses[i]].where((v) => !v.isBismillah).length;
      status = count == 1 ? '1 verse' : '$count verses';
    } else {
      final where = verse.isBismillah ? 'Bismillah' : 'Verse ${verse.number} of ${surah.ayahCount}';
      final String who;
      if (s.inTranslation) {
        who = '${Config.translationLanguage} · ${Config.translationVoiceName}';
      } else if (s.repeating) {
        who = '${reciter.name} · ${s.recitation} of ${countLabel(s.repeatCount)}';
      } else {
        who = 'Arabic · ${reciter.name}';
      }
      status = '$where\n$who';
    }

    return Material(
      color: scheme.surface,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(
              value: !active || verses.isEmpty
                  ? 0
                  : p == null
                  ? (s.verseIndex + 1) / verses.length
                  : (s.verseIndex - p.start + 1) / (p.end - p.start + 1),
              minHeight: 3,
              backgroundColor: scheme.outline,
            ),
            if (active && s.memorizing)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: Row(
                  children: [
                    InputChip(
                      avatar: Icon(Icons.school, size: 18, color: scheme.primary),
                      label: Text(
                        '${_capitalized(versesLabel(verses[s.range!.start].number, verses[s.range!.end].number))}'
                        ' · round ${s.round} of ${countLabel(s.blockRepeat)}',
                      ),
                      onPressed: () => showMemorizeSheet(context, surah, verses, from: s.range!.start, within: p),
                      deleteButtonTooltipMessage: 'Stop memorizing',
                      onDeleted: () {
                        // In a passage, stop rather than play on into the surah.
                        if (p != null) player.pause();
                        player.stopMemorizing();
                      },
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      status,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: active && s.error != null ? scheme.error : null,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Whole surahs only: a passage is part of one.
                  if (p == null) DownloadButton(surah),
                  FilterChip(
                    label: Text('${Config.translationLanguage} voice'),
                    // While memorizing, the block's own setting.
                    selected: active ? s.speaksTranslation : s.translationOn,
                    onSelected: (_) => player.toggleTranslation(),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  PopupMenuButton<int>(
                    tooltip: 'Repeat the Arabic of each verse',
                    initialValue: s.repeatCount,
                    onSelected: player.setRepeat,
                    itemBuilder: (_) => [
                      const PopupMenuItem(enabled: false, child: Text('Recite the Arabic')),
                      for (final n in repeatChoices)
                        PopupMenuItem(value: n, child: Text(n == 1 ? 'Once (no repeat)' : '${countLabel(n)} times')),
                    ],
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Icon(
                            s.repeating ? Icons.repeat_on : Icons.repeat,
                            color: s.repeating ? scheme.primary : null,
                          ),
                          if (s.repeating)
                            Positioned(
                              right: 2,
                              bottom: 4,
                              child: Text(
                                countLabel(s.repeatCount),
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: scheme.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Previous verse',
                    iconSize: 32,
                    icon: const Icon(Icons.skip_previous),
                    onPressed: active ? player.previous : null,
                  ),
                  SizedBox.square(
                    dimension: 60,
                    child: active && s.buffering
                        ? const Padding(padding: EdgeInsets.all(14), child: CircularProgressIndicator(strokeWidth: 3))
                        : IconButton.filled(
                            tooltip: playing ? 'Pause' : 'Play',
                            iconSize: 34,
                            icon: Icon(playing ? Icons.pause : Icons.play_arrow),
                            onPressed: () {
                              if (active && s.error == null) {
                                player.togglePlay();
                              } else if (p == null) {
                                player.start(surah, verses, startIndex());
                              } else {
                                player.playPassage(surah, verses, p.start, p.end, from: startIndex());
                              }
                            },
                          ),
                  ),
                  IconButton(
                    tooltip: 'Next verse',
                    iconSize: 32,
                    icon: const Icon(Icons.skip_next),
                    onPressed: active && s.verseIndex < player.lastReachable ? player.next : null,
                  ),
                  PopupMenuButton<double>(
                    tooltip: 'Playback speed',
                    initialValue: s.speed,
                    onSelected: player.setSpeed,
                    itemBuilder: (_) => [for (final v in _speeds) PopupMenuItem(value: v, child: Text(_speedLabel(v)))],
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: Center(child: Text(_speedLabel(s.speed), style: theme.textTheme.labelLarge)),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _capitalized(String s) => s[0].toUpperCase() + s.substring(1);

  static String _speedLabel(double v) => '${v.toString().replaceFirst(RegExp(r'\.0$'), '')}×';
}
