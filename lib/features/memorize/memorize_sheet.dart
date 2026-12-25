import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import '../../player/playback_controller.dart';

/// Counts to choose from; 0 is without end.
const repeatChoices = [1, 2, 3, 5, 7, 10, 20, 0];

String countLabel(int n) => n == 0 ? '∞' : '$n';

/// "verses 5–10", or "verse 5" for one verse.
String versesLabel(int first, int last) => first == last ? 'verse $first' : 'verses $first–$last';

/// Opens the memorize sheet at verse index [from]. Within a special passage,
/// [within] limits the choice of verses to the passage (indexes), and
/// playback stops when the block is done.
Future<void> showMemorizeSheet(
  BuildContext context,
  SurahInfo surah,
  List<Verse> verses, {
  required int from,
  VerseRange? within,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _MemorizeSheet(surah, verses, from: from, within: within),
  );
}

/// Sets up memorizing a block of verses: which verses, how many times each
/// verse's Arabic is recited, and how many rounds of the whole block.
class _MemorizeSheet extends ConsumerStatefulWidget {
  const _MemorizeSheet(this.surah, this.verses, {required this.from, this.within});
  final SurahInfo surah;
  final List<Verse> verses;
  final int from;
  final VerseRange? within;

  @override
  ConsumerState<_MemorizeSheet> createState() => _MemorizeSheetState();
}

class _MemorizeSheetState extends ConsumerState<_MemorizeSheet> {
  /// Indexes of the numbered verses: the Bismillah is not memorized alone.
  late final List<int> _choices = [
    for (var i = widget.within?.start ?? 0; i <= (widget.within?.end ?? widget.verses.length - 1); i++)
      if (!widget.verses[i].isBismillah) i,
  ];
  late int _start;
  late int _end;
  late int _perVerse;
  late int _rounds;
  late bool _translation;

  @override
  void initState() {
    super.initState();
    final s = ref.read(playbackProvider);
    var range = s.surah?.number == widget.surah.number && s.memorizing ? s.range : null;
    if (range != null && !(_choices.contains(range.start) && _choices.contains(range.end))) range = null;
    final within = widget.within;
    // In a passage, the whole passage by default; else five verses from here.
    _start =
        range?.start ??
        (within != null ? _choices.first : (_choices.contains(widget.from) ? widget.from : _choices.first));
    _end =
        range?.end ??
        (within != null ? _choices.last : _choices.lastWhere((i) => i <= _start + 4, orElse: () => _start));
    // Without end, the first verse would never give way to the second.
    _perVerse = s.repeatCount == 0 ? 1 : s.repeatCount;
    _rounds = s.blockRepeat;
    _translation = s.blockTranslation;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(playbackProvider);
    final player = ref.read(playbackProvider.notifier);
    final active = s.surah?.number == widget.surah.number && s.memorizing;
    final inPassage = widget.within != null;

    Widget verseMenu(String label, int value, ValueChanged<int> onChanged, {required int min}) {
      return Expanded(
        child: DropdownButtonFormField<int>(
          // The field keeps its own value: rebuild it when ours changes.
          key: ValueKey((label, value, min)),
          initialValue: value,
          isExpanded: true,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
          menuMaxHeight: 360,
          items: [
            for (final i in _choices)
              if (i >= min) DropdownMenuItem(value: i, child: Text('Verse ${widget.verses[i].number}')),
          ],
          onChanged: (v) => onChanged(v!),
        ),
      );
    }

    Widget counts(
      String title,
      String hint,
      int value,
      ValueChanged<int> onChanged, {
      required String one,
      bool endless = true,
    }) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: theme.textTheme.titleSmall),
          const SizedBox(height: 2),
          Text(hint, style: theme.textTheme.bodySmall),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final n in repeatChoices)
                if (endless || n != 0)
                  ChoiceChip(
                    label: Text(switch (n) {
                      1 => one,
                      0 => '∞',
                      _ => '$n×',
                    }),
                    selected: value == n,
                    onSelected: (_) => onChanged(n),
                  ),
            ],
          ),
        ],
      );
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Memorize ${widget.surah.englishName}', style: theme.textTheme.titleLarge),
            const SizedBox(height: 20),
            Row(
              children: [
                verseMenu(
                  'From',
                  _start,
                  (v) => setState(() {
                    _start = v;
                    if (_end < v) _end = v;
                  }),
                  min: _choices.first,
                ),
                const SizedBox(width: 12),
                verseMenu('To', _end, (v) => setState(() => _end = v), min: _start),
              ],
            ),
            const SizedBox(height: 24),
            counts(
              'Each verse',
              'How many times the Arabic of each verse is recited.',
              _perVerse,
              (n) => setState(() => _perVerse = n),
              one: 'Once',
              endless: false,
            ),
            const SizedBox(height: 20),
            counts(
              'Whole block',
              inPassage
                  ? 'How many rounds of the block, then it stops.'
                  : 'How many rounds of the block, then it moves on to the next verse.',
              _rounds,
              (n) => setState(() => _rounds = n),
              one: 'Once',
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('English translation'),
              subtitle: const Text('Read the translation aloud after each verse. Off: Arabic only.'),
              value: _translation,
              onChanged: (v) => setState(() => _translation = v),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              icon: const Icon(Icons.play_arrow),
              label: Text('Start: ${versesLabel(widget.verses[_start].number, widget.verses[_end].number)}'),
              onPressed: () {
                player.memorize(
                  widget.surah,
                  widget.verses,
                  _start,
                  _end,
                  perVerse: _perVerse,
                  rounds: _rounds,
                  translation: _translation,
                  stopAtEnd: inPassage,
                );
                Navigator.of(context).pop();
              },
            ),
            if (active) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () {
                  if (inPassage) player.pause();
                  player.stopMemorizing();
                  Navigator.of(context).pop();
                },
                child: Text(inPassage ? 'Stop memorizing' : 'Stop memorizing, play the whole surah'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
