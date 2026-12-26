import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../player/playback_controller.dart';
import '../my/my_memorization.dart';
import '../reader/reader_screen.dart';
import '../special/passage_screen.dart';
import '../special/special_data.dart';
import '../special/special_list_screen.dart' show locationOf;
import 'quran_text_store.dart';
import 'search_engine.dart';
import 'spoken_query.dart';
import 'voice_sheet.dart';

/// Search as you type: surahs by name in any spelling, verse references
/// (2:255, kahf 10), special and saved verses, and the words of the
/// translation or the Arabic.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.within, this.onOpenHere, this.handsFree = false});

  /// The surah open in the reader, if search was opened from one: offers
  /// to search only in it.
  final SurahInfo? within;

  /// Shows a verse of [within] in the reader it was opened from, instead of
  /// opening another.
  final void Function(int verse)? onOpenHere;

  /// Opened by the voice button of a headset: listens right away, and plays
  /// the surah or verse asked for, as the phone may be locked in a pocket.
  final bool handsFree;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _field = TextEditingController();
  Timer? _debounce;
  String _query = '';
  bool _onlyHere = false;

  /// How many verse results are shown; more on request.
  int _shown = _page;
  static const _page = 50;

  @override
  void initState() {
    super.initState();
    // Start getting the text right away, so it is ready by the time a word
    // is typed.
    ref.read(quranTextProvider);
    if (widget.handsFree) WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_speak()));
  }

  Future<void> _speak() async {
    FocusScope.of(context).unfocus();
    final said = await showVoiceSheet(context, ref);
    if (said == null || !mounted) return;
    var surahs = const <SurahInfo>[];
    try {
      // Still loading if the button has just started the app.
      surahs = await ref.read(surahsProvider.future);
    } on Exception {
      // Offline on the first run: only the words can be searched.
    }
    if (!mounted) return;
    final query = spokenQuery(said, surahs);
    _setQuery(query);
    if (widget.handsFree) await _playSpoken(query, surahs);
  }

  /// Plays what was asked for, if that is clear; else the results stay.
  Future<void> _playSpoken(String query, List<SurahInfo> surahs) async {
    final target = spokenTarget(query, surahs);
    if (target == null) return;
    final surah = target.surah;
    try {
      final verses = await ref.read(versesProvider(surah.number).future);
      if (!mounted || _query != query) return;
      final at = verses.indexWhere((v) => v.number == target.from);
      if (at < 0) return;
      final player = ref.read(playbackProvider.notifier);
      // "Kahf 1 to 10" stops after verse 10; "Kahf 10" plays on from there.
      final last = target.to > target.from && target.to < surah.ayahCount
          ? verses.indexWhere((v) => v.number == target.to)
          : -1;
      unawaited(last < 0 ? player.start(surah, verses, at) : player.playPassage(surah, verses, at, last));
      ref.read(recentSearchesProvider.notifier).add(query);
      unawaited(
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => ReaderScreen(surah: surah, atVerse: target.from == 1 ? null : target.from),
          ),
        ),
      );
    } on Exception {
      // Offline and not on the device; the results are still there to open.
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _field.dispose();
    super.dispose();
  }

  void _onChanged(String text) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 150), () {
      if (!mounted) return;
      setState(() {
        _query = text.trim();
        _shown = _page;
      });
    });
  }

  void _setQuery(String text) {
    _field.text = text;
    _field.selection = TextSelection.collapsed(offset: text.length);
    _debounce?.cancel();
    setState(() {
      _query = text.trim();
      _shown = _page;
    });
  }

  void _open(Widget screen) {
    ref.read(recentSearchesProvider.notifier).add(_query);
    FocusScope.of(context).unfocus();
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  void _openVerse(SurahInfo surah, int verse, {int? to}) {
    if (to == null || to == verse) {
      final here = widget.onOpenHere;
      if (here != null && surah.number == widget.within?.number) {
        ref.read(recentSearchesProvider.notifier).add(_query);
        Navigator.of(context).pop();
        here(verse);
        return;
      }
      _open(ReaderScreen(surah: surah, atVerse: verse));
    } else {
      _open(
        ReaderScreen(
          surah: surah,
          only: (first: verse, last: to),
          title: '${surah.englishName} ${surah.number}:$verse–$to',
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final within = widget.within;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: TextField(
          controller: _field,
          autofocus: !widget.handsFree,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: within != null && _onlyHere ? 'Search in ${within.englishName}' : 'Surah, 2:255 or words',
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
          ),
          onChanged: _onChanged,
          onSubmitted: (t) {
            _setQuery(t);
            ref.read(recentSearchesProvider.notifier).add(t);
          },
        ),
        actions: [
          if (_field.text.isNotEmpty || _query.isNotEmpty)
            IconButton(tooltip: 'Clear', icon: const Icon(Icons.close), onPressed: () => _setQuery('')),
          IconButton(tooltip: 'Search by voice', icon: const Icon(Icons.mic_none), onPressed: _speak),
        ],
      ),
      body: Column(
        children: [
          if (within != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              child: Row(
                children: [
                  ChoiceChip(
                    label: const Text('All surahs'),
                    selected: !_onlyHere,
                    onSelected: (_) => setState(() => _onlyHere = false),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text('In ${within.englishName}'),
                    selected: _onlyHere,
                    onSelected: (_) => setState(() => _onlyHere = true),
                  ),
                ],
              ),
            ),
          Expanded(child: _query.isEmpty ? _Start(onPick: _setQuery) : _results(context)),
        ],
      ),
    );
  }

  Widget _results(BuildContext context) {
    final theme = Theme.of(context);
    final surahs = ref.watch(surahsProvider).value ?? const <SurahInfo>[];
    final byNumber = {for (final s in surahs) s.number: s};
    final here = _onlyHere ? widget.within : null;
    final q = _query;
    final rows = <Widget>[];

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(text, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
    );

    // A verse reference: straight to it.
    final ref_ =
        parseReference(q, here == null ? surahs : [here]) ??
        (here != null && RegExp(r'^\d{1,3}(\s*[-–]\s*\d{1,3})?$').hasMatch(q)
            ? parseReference('${here.number}:$q', [here])
            : null);
    if (ref_ != null) {
      final s = ref_.surah;
      final single = ref_.from == ref_.to;
      rows.add(
        ListTile(
          leading: Icon(Icons.east, color: theme.colorScheme.primary),
          title: Text(
            single
                ? '${s.englishName} ${s.number}:${ref_.from}'
                : '${s.englishName} ${s.number}:${ref_.from}–${ref_.to}',
          ),
          subtitle: Text(single ? 'Go to the verse' : 'Open just these verses'),
          onTap: () => _openVerse(s, ref_.from, to: ref_.to),
        ),
      );
    }

    // Surahs.
    if (here == null) {
      final found = searchSurahs(surahs, q).take(6).toList();
      if (found.isNotEmpty) {
        rows.add(heading('Surahs'));
        for (final s in found) {
          rows.add(
            ListTile(
              leading: SizedBox(
                width: 32,
                child: Center(child: Text('${s.number}', style: theme.textTheme.titleSmall)),
              ),
              title: Text(s.englishName),
              subtitle: Text('${s.meaning} · ${s.ayahCount} verses', style: theme.textTheme.bodySmall),
              trailing: Text(
                s.arabicName,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontFamily: Fonts.arabic,
                  fontSize: 17,
                  letterSpacing: 0,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              onTap: () => _open(ReaderScreen(surah: s)),
            ),
          );
        }
      }
    }

    // Special verses and your saved verses.
    if (!isArabic(q)) {
      final special = ref.watch(specialDataProvider).value;
      final passages = [
        for (final p in special?.passages ?? const <Passage>[])
          if ((here == null || p.segments.any((s) => s.surah == here.number)) &&
              textMatches(q, [p.title, p.subtitle, p.singledOutFor]))
            p,
      ];
      final mine = [
        for (final m in ref.watch(myMemorizationProvider).items)
          if ((here == null || m.surah == here.number) &&
              textMatches(q, [m.name, m.note, byNumber[m.surah]?.englishName ?? '']))
            m,
      ];
      if (passages.isNotEmpty || mine.isNotEmpty) {
        rows.add(heading('Special and saved verses'));
        for (final p in passages) {
          rows.add(
            ListTile(
              leading: Icon(Icons.auto_awesome_outlined, color: theme.colorScheme.primary),
              title: Text(p.title),
              subtitle: Text(locationOf(p, surahs), style: theme.textTheme.bodySmall),
              onTap: () => _open(PassageScreen(p)),
            ),
          );
        }
        for (final m in mine) {
          final s = byNumber[m.surah];
          if (s == null) continue;
          rows.add(
            ListTile(
              leading: Icon(Icons.bookmark_outline, color: theme.colorScheme.primary),
              title: Text(m.name),
              subtitle: Text(
                m.from == m.to
                    ? '${s.englishName} ${s.number}:${m.from}'
                    : '${s.englishName} ${s.number}:${m.from}–${m.to}',
                style: theme.textTheme.bodySmall,
              ),
              onTap: () => _open(ReaderScreen(surah: s, only: (first: m.from, last: m.to), title: m.name)),
            ),
          );
        }
      }
    }

    // The words of the verses.
    final words = queryWords(q);
    if (words.join().length >= 2 && !RegExp(r'^[\d\s:.\-–]+$').hasMatch(q)) {
      switch (ref.watch(quranTextProvider)) {
        case AsyncData(value: final text):
          final result = _search(text, q, here?.number);
          final arabic = isArabic(q);
          if (result.hits.isNotEmpty || rows.isEmpty) {
            rows.add(
              heading(
                result.hits.isEmpty
                    ? 'Verses · no matches'
                    : 'Verses · ${result.hits.length}${result.anywhere && !arabic ? ' (inside words)' : ''}',
              ),
            );
          }
          for (final i in result.hits.take(_shown)) {
            final s = byNumber[text.surahs[i]];
            if (s == null) continue;
            rows.add(
              _VerseResult(
                place: '${s.englishName} ${s.number}:${text.verses[i]}',
                text: arabic ? text.ar[i] : text.en[i],
                words: words,
                arabic: arabic,
                anywhere: result.anywhere,
                onTap: () => _openVerse(s, text.verses[i]),
              ),
            );
          }
          if (result.hits.length > _shown) {
            rows.add(
              Padding(
                padding: const EdgeInsets.all(12),
                child: Center(
                  child: OutlinedButton(
                    onPressed: () => setState(() => _shown += _page),
                    child: Text('Show more (${result.hits.length - _shown} left)'),
                  ),
                ),
              ),
            );
          }
        case AsyncError():
          rows.add(heading('Verses'));
          rows.add(
            ListTile(
              leading: const Icon(Icons.cloud_off),
              title: const Text('Could not get the Quran text for searching verses'),
              subtitle: const Text('Check your connection. Surah names and references still work.'),
              trailing: TextButton(onPressed: () => ref.invalidate(quranTextProvider), child: const Text('Retry')),
            ),
          );
        default:
          rows.add(heading('Verses'));
          rows.add(
            const ListTile(
              leading: SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2.5)),
              title: Text('Getting the Quran text for searching…'),
              subtitle: Text('About 3 MB, only this once. Then search works offline.'),
            ),
          );
      }
    }

    if (rows.isEmpty) {
      rows.add(
        Padding(
          padding: const EdgeInsets.all(32),
          child: Text('Nothing found for “$q”', textAlign: TextAlign.center, style: theme.textTheme.bodyMedium),
        ),
      );
    }
    rows.add(const SizedBox(height: 24));
    return ListView(keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: rows);
  }

  // The last verse search, so rebuilding does not search again.
  (QuranText, String, int?)? _lastKey;
  ({List<int> hits, bool anywhere})? _last;

  ({List<int> hits, bool anywhere}) _search(QuranText text, String q, int? surah) {
    final key = (text, q, surah);
    if (_lastKey != key || _last == null) {
      _lastKey = key;
      _last = searchVerses(text, q, surah: surah);
    }
    return _last!;
  }
}

/// Before anything is typed: recent searches, or examples.
class _Start extends ConsumerWidget {
  const _Start({required this.onPick});
  final void Function(String) onPick;

  static const _examples = [
    ('rahman', 'A surah, in any spelling'),
    ('2:255', 'A verse'),
    ('kahf 1-10', 'A range of verses'),
    ('kursi', 'Special and saved verses'),
    ('patien', 'Words in the translation, even partly typed'),
    ('الرحمن', 'Words in the Arabic, without vowel marks'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final recent = ref.watch(recentSearchesProvider);
    return ListView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      children: [
        if (recent.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Recent searches',
                    style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
                  ),
                ),
                TextButton(onPressed: ref.read(recentSearchesProvider.notifier).clear, child: const Text('Clear')),
              ],
            ),
          ),
          for (final r in recent)
            ListTile(
              leading: const Icon(Icons.history),
              title: Text(r),
              trailing: IconButton(
                tooltip: 'Remove $r',
                icon: const Icon(Icons.close, size: 20),
                onPressed: () => ref.read(recentSearchesProvider.notifier).remove(r),
              ),
              onTap: () => onPick(r),
            ),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text('Try', style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
        ),
        for (final (q, what) in _examples)
          ListTile(
            dense: true,
            leading: const Icon(Icons.search, size: 20),
            title: Text(
              q,
              style: isArabic(q) ? TextStyle(fontFamily: Fonts.arabic, fontSize: 18, letterSpacing: 0) : null,
            ),
            subtitle: Text(what),
            onTap: () => onPick(q),
          ),
      ],
    );
  }
}

/// In a long verse whose first match is far in, starts shortly before it,
/// so the match shows.
List<(String, bool)> _snippet(List<(String, bool)> pieces) {
  final first = pieces.indexWhere((p) => p.$2);
  if (first <= 0) return pieces;
  final before = pieces.take(first).map((p) => p.$1).join();
  if (before.length < 220) return pieces;
  // Keep about 80 characters before the match, from the start of a word.
  final cut = before.indexOf(RegExp(r'\s'), before.length - 80);
  return [('…${cut < 0 ? '' : before.substring(cut + 1)}', false), ...pieces.skip(first)];
}

class _VerseResult extends StatelessWidget {
  const _VerseResult({
    required this.place,
    required this.text,
    required this.words,
    required this.arabic,
    required this.anywhere,
    required this.onTap,
  });
  final String place;
  final String text;
  final List<String> words;
  final bool arabic;
  final bool anywhere;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final base = arabic
        ? TextStyle(fontFamily: Fonts.arabic, fontSize: 21, height: 1.9, letterSpacing: 0, color: scheme.onSurface)
        : theme.textTheme.bodyMedium;
    final mark = TextStyle(
      fontWeight: FontWeight.w700,
      color: scheme.primary,
      backgroundColor: scheme.primary.withValues(alpha: 0.10),
    );
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(place, style: theme.textTheme.labelMedium?.copyWith(color: scheme.primary)),
            const SizedBox(height: 4),
            Text.rich(
              TextSpan(
                children: [
                  for (final (piece, hit) in _snippet(highlight(text, words, arabic: arabic, anywhere: anywhere)))
                    TextSpan(text: piece, style: hit ? mark : null),
                ],
              ),
              style: base,
              textDirection: arabic ? TextDirection.rtl : TextDirection.ltr,
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
