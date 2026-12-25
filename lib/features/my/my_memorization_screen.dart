import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/progress.dart';
import '../../core/providers.dart';
import '../../data/models.dart';
import '../reader/reader_screen.dart';
import '../surahs/surah_list_screen.dart' show LoadError;
import 'my_memorization.dart';
import 'my_verses_dialog.dart';

/// The surahs you are memorizing now, the verses you saved, and what you
/// have finished.
class MyMemorizationScreen extends ConsumerWidget {
  const MyMemorizationScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final surahs = ref.watch(surahsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('My memorization')),
      body: switch (surahs) {
        AsyncData(:final value) => _Body(value),
        AsyncError(:final error) => LoadError('$error', onRetry: () => ref.invalidate(surahsProvider)),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body(this.surahs);
  final List<SurahInfo> surahs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final progress = ref.watch(progressProvider);
    final my = ref.watch(myMemorizationProvider);
    final byNumber = {for (final s in surahs) s.number: s};
    final groups = groupMemorizing(progress, my, {for (final s in surahs) s.number: s.ayahCount});

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: Text(text, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
    );
    Widget hint(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Text(text, style: theme.textTheme.bodySmall),
    );

    void openSurah(SurahInfo s) => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ReaderScreen(surah: s, initialVerse: firstNotMemorized(progress, s.number, 1, s.ayahCount)),
      ),
    );

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        heading('Memorizing now'),
        if (groups.now.isEmpty)
          hint('Surahs you start memorizing show here: mark a verse as learning, or memorize a block of verses.'),
        for (final e in groups.now)
          if (byNumber[e.surah] case final s?)
            ListTile(
              contentPadding: const EdgeInsets.fromLTRB(16, 2, 4, 2),
              leading: SizedBox(
                width: 40,
                child: Center(child: Text('${s.number}', style: theme.textTheme.titleSmall)),
              ),
              title: Text(s.englishName, style: theme.textTheme.titleMedium),
              subtitle: Text(
                'Memorized ${e.progress.memorized} / ${s.ayahCount}'
                '${e.progress.learning > 0 ? ' · learning ${e.progress.learning}' : ''}',
                style: theme.textTheme.bodySmall,
              ),
              trailing: IconButton(
                tooltip: 'Remove ${s.englishName} from Memorizing now',
                icon: const Icon(Icons.close),
                onPressed: () {
                  ref.read(myMemorizationProvider.notifier).hide(s.number);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('${s.englishName} removed. It comes back when you work on it again.'),
                      action: SnackBarAction(
                        label: 'Undo',
                        onPressed: () => ref
                            .read(myMemorizationProvider.notifier)
                            .touch(s.number, at: DateTime.fromMillisecondsSinceEpoch(my.activity[s.number] ?? 0)),
                      ),
                    ),
                  );
                },
              ),
              onTap: () => openSurah(s),
            ),
        heading('My verses'),
        if (my.items.isEmpty) hint('Tap the bookmark under any verse to save it here, with your own name and note.'),
        for (final (index, item) in my.items.indexed)
          if (byNumber[item.surah] case final s?) _MyVersesTile(item, s, index: index),
        if (groups.done.isNotEmpty)
          Theme(
            // No divider lines around the expansion tile.
            data: theme.copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              title: Text(
                'Done · ${groups.done.length}',
                style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
              ),
              subtitle: Text('Fully memorized surahs, for revision', style: theme.textTheme.bodySmall),
              children: [
                for (final e in groups.done)
                  if (byNumber[e.surah] case final s?)
                    ListTile(
                      leading: Icon(Icons.check_circle, color: theme.colorScheme.primary),
                      title: Text(s.englishName),
                      subtitle: Text('${s.ayahCount} verses', style: theme.textTheme.bodySmall),
                      onTap: () =>
                          Navigator.of(context)
                              .push(MaterialPageRoute<void>(builder: (_) => ReaderScreen(surah: s, initialVerse: 1))),
                    ),
              ],
            ),
          ),
      ],
    );
  }
}

enum _Action { edit, delete }

class _MyVersesTile extends ConsumerWidget {
  const _MyVersesTile(this.item, this.surah, {required this.index});
  final MyVerses item;
  final SurahInfo surah;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final progress = ref.watch(progressProvider);
    final p = progress.ofVerses(item.surah, item.from, item.to);
    final done = p.memorized == item.length;
    final where = item.from == item.to
        ? '${surah.englishName} ${item.surah}:${item.from}'
        : '${surah.englishName} ${item.surah}:${item.from}–${item.to}';

    return ListTile(
      contentPadding: const EdgeInsets.fromLTRB(16, 2, 4, 2),
      leading: SizedBox(
        width: 40,
        child: Icon(
          done ? Icons.check_circle : Icons.bookmark_outline,
          color: done ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
        ),
      ),
      title: Text(item.name, style: theme.textTheme.titleMedium),
      subtitle: Text.rich(
        TextSpan(
          children: [
            TextSpan(text: where),
            if (p.memorized + p.learning > 0)
              TextSpan(
                text: done ? '\nMemorized' : '\nMemorized ${p.memorized} / ${item.length}',
                style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.w600),
              ),
            if (item.note.isNotEmpty)
              TextSpan(
                text: '\n${item.note}',
                style: const TextStyle(fontStyle: FontStyle.italic),
              ),
          ],
        ),
        style: theme.textTheme.bodySmall,
      ),
      trailing: PopupMenuButton<_Action>(
        tooltip: 'More for ${item.name}',
        onSelected: (a) {
          final my = ref.read(myMemorizationProvider.notifier);
          switch (a) {
            case _Action.edit:
              showMyVersesDialog(context, ref, surah, editing: item);
            case _Action.delete:
              my.remove(item.id);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('${item.name} deleted'),
                  action: SnackBarAction(label: 'Undo', onPressed: () => my.restore(item, index)),
                ),
              );
          }
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: _Action.edit, child: Text('Edit')),
          PopupMenuItem(value: _Action.delete, child: Text('Delete')),
        ],
      ),
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ReaderScreen(
            surah: surah,
            only: (first: item.from, last: item.to),
            title: item.name,
            initialVerse: firstNotMemorized(progress, item.surah, item.from, item.to),
          ),
        ),
      ),
    );
  }
}
