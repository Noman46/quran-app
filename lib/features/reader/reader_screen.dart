import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../core/config.dart';
import '../../core/progress.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../player/playback_controller.dart';
import '../memorize/memorize_sheet.dart';
import '../practice/practice_sheet.dart';
import '../practice/recordings.dart';
import '../reciters/reciter_picker.dart';
import '../surahs/surah_list_screen.dart' show LoadError;

/// The verses of one surah, following the audio.
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.surah});
  final SurahInfo surah;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  final _scroll = ItemScrollController();

  SurahInfo get _surah => widget.surah;

  /// The verse to open at: the one playing, else where listening stopped.
  int _startIndex(List<Verse> verses) {
    final s = ref.read(playbackProvider);
    if (s.surah?.number == _surah.number) return s.verseIndex;
    if (s.last?.surah != _surah.number) return 0;
    final i = verses.indexWhere((v) => v.number == s.last!.verse);
    return i < 0 ? 0 : i;
  }

  @override
  Widget build(BuildContext context) {
    final verses = ref.watch(versesProvider(_surah.number));

    // Keep the verse being played in view.
    ref.listen(playbackProvider.select((s) => s.surah?.number == _surah.number ? s.verseIndex : null), (_, index) {
      if (index != null && _scroll.isAttached) {
        _scroll.scrollTo(index: index, duration: const Duration(milliseconds: 350));
      }
    });

    // Offer to mark a block as memorized once all its rounds are played.
    ref.listen(playbackProvider.select((s) => s.finished), (_, done) {
      if (done == null || done.surah != _surah.number) return;
      final verses = [for (var v = done.firstVerse; v <= done.lastVerse; v++) v];
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Finished ${versesLabel(done.firstVerse, done.lastVerse)}'),
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: 'Mark memorized',
          onPressed: () => ref.read(progressProvider.notifier).set(_surah.number, verses, MemoryStatus.memorized),
        ),
      ));
    });

    final progress = ref.watch(progressProvider).of(_surah.number);
    final loaded = verses.value;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_surah.englishName),
            Text(
              progress.memorized + progress.learning == 0
                  ? _surah.meaning
                  : 'Memorized ${progress.memorized} / ${_surah.ayahCount}'
                      '${progress.learning > 0 ? ' · learning ${progress.learning}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Memorize verses',
            icon: const Icon(Icons.school_outlined),
            onPressed: loaded == null
                ? null
                : () => showMemorizeSheet(context, _surah, loaded, from: _startIndex(loaded)),
          ),
          const ReciterButton(),
          PopupMenuButton<MemoryStatus?>(
            tooltip: 'Progress',
            onSelected: (status) => ref.read(progressProvider.notifier).set(
                  _surah.number,
                  [for (var v = 1; v <= _surah.ayahCount; v++) v],
                  status,
                ),
            itemBuilder: (_) => const [
              PopupMenuItem(value: MemoryStatus.memorized, child: Text('Mark whole surah memorized')),
              PopupMenuItem(value: MemoryStatus.learning, child: Text('Mark whole surah learning')),
              PopupMenuItem(value: null, child: Text('Clear progress')),
            ],
          ),
        ],
      ),
      body: switch (verses) {
        // Changing reciter refetches the verses: keep showing them meanwhile.
        AsyncValue(:final value?, hasError: false) => Column(
            children: [
              Expanded(child: _VerseList(_surah, value, _scroll, initialIndex: _startIndex(value))),
              _PlayerBar(_surah, value, startIndex: () => _startIndex(value)),
            ],
          ),
        AsyncError(:final error) => LoadError('$error', onRetry: () => ref.invalidate(versesProvider(_surah.number))),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _VerseList extends ConsumerWidget {
  const _VerseList(this.surah, this.verses, this.scroll, {required this.initialIndex});
  final SurahInfo surah;
  final List<Verse> verses;
  final ItemScrollController scroll;
  final int initialIndex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final active = ref.watch(playbackProvider.select((s) => s.surah?.number == surah.number));
    final current = ref.watch(playbackProvider.select((s) => s.verseIndex));
    final inTranslation = ref.watch(playbackProvider.select((s) => s.inTranslation));
    final range = ref.watch(playbackProvider.select((s) => s.range));
    final progress = ref.watch(progressProvider.select((p) => p[surah.number])) ?? const {};
    final recorded = ref.watch(recordingsProvider).value ?? const {};

    return ScrollablePositionedList.builder(
      itemScrollController: scroll,
      initialScrollIndex: initialIndex,
      padding: const EdgeInsets.symmetric(vertical: 8),
      itemCount: verses.length + 1,
      itemBuilder: (context, i) {
        if (i == verses.length) return const _Credits();
        final isCurrent = active && i == current;
        final v = verses[i];
        return _VerseTile(
          v,
          // Which half of the verse is being read aloud, if either.
          speaking: isCurrent ? (inTranslation ? _Part.translation : _Part.arabic) : null,
          inBlock: active && range != null && i >= range.start && i <= range.end,
          status: progress[v.number],
          recorded: recorded.contains(recordingKey(surah.number, v.number)),
          onTap: () => ref.read(playbackProvider.notifier).start(surah, verses, i),
          onPractise: () => showPracticeSheet(context, ref, surah, v),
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
                  if (!verse.isBismillah) _StatusButton(status, onPressed: onStatusTap),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _arabicDigits(int n) =>
      String.fromCharCodes('$n'.codeUnits.map((c) => c - 0x30 + 0x0660));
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
  const _PlayerBar(this.surah, this.verses, {required this.startIndex});
  final SurahInfo surah;
  final List<Verse> verses;
  final int Function() startIndex;

  static const _speeds = [0.75, 1.0, 1.25, 1.5];


  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final s = ref.watch(playbackProvider);
    final player = ref.read(playbackProvider.notifier);
    // The player may hold a different surah than the one being read.
    final active = s.surah?.number == surah.number;
    final playing = active && s.playing;
    final verse = active ? s.verse : null;
    final reciter = ref.watch(reciterProvider);

    final String status;
    if (active && s.error != null) {
      status = s.error!;
    } else if (verse == null) {
      status = '${surah.ayahCount} verses';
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
              value: active && verses.isNotEmpty ? (s.verseIndex + 1) / verses.length : 0,
              minHeight: 3,
              backgroundColor: scheme.outline,
            ),
            if (active && s.range != null)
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
                      onPressed: () => showMemorizeSheet(context, surah, verses, from: s.range!.start),
                      deleteButtonTooltipMessage: 'Stop memorizing',
                      onDeleted: player.stopMemorizing,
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
                            onPressed: () =>
                                active && s.error == null ? player.togglePlay() : player.start(surah, verses, startIndex()),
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
                    itemBuilder: (_) => [
                      for (final v in _speeds) PopupMenuItem(value: v, child: Text(_speedLabel(v))),
                    ],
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
