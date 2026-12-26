import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/progress.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../player/playback_controller.dart';
import '../downloads/downloads.dart';
import '../downloads/downloads_screen.dart';
import '../reader/reader_screen.dart';
import '../reciters/reciter_picker.dart';
import '../search/search_screen.dart';
import '../my/my_memorization.dart';
import '../my/my_memorization_screen.dart';
import '../special/special_list_screen.dart';

class SurahListScreen extends ConsumerWidget {
  const SurahListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final surahs = ref.watch(surahsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Quran'),
        actions: [
          IconButton(
            tooltip: 'Search',
            icon: const Icon(Icons.search),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SearchScreen())),
          ),
          IconButton(
            tooltip: 'Downloads',
            icon: const Icon(Icons.download_outlined),
            onPressed: () =>
                Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const DownloadsScreen())),
          ),
          const ReciterButton(),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: switch (surahs) {
          AsyncData(:final value) => _SurahList(value),
          AsyncError(:final error) => LoadError('$error', onRetry: () => ref.invalidate(surahsProvider)),
          _ => const Center(child: CircularProgressIndicator()),
        },
      ),
    );
  }
}

class _SurahList extends ConsumerWidget {
  const _SurahList(this.surahs);
  final List<SurahInfo> surahs;

  void _open(BuildContext context, SurahInfo surah) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ReaderScreen(surah: surah)));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final last = ref.watch(playbackProvider.select((s) => s.last));
    final lastSurah = last == null ? null : surahs.where((s) => s.number == last.surah).firstOrNull;
    // The continue card, if there is a place to continue from, then the
    // My memorization and special verses cards.
    final header = (lastSurah == null ? 0 : 1) + 2;
    final progress = ref.watch(progressProvider);
    final reciter = ref.watch(reciterProvider).id;
    final downloaded = ref.watch(downloadsProvider.select((d) => d.done));

    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: surahs.length + header,
      separatorBuilder: (_, i) => i < header ? const SizedBox.shrink() : const Divider(height: 1, indent: 72),
      itemBuilder: (context, i) {
        if (i == header - 1) return const _SpecialCard();
        if (i == header - 2) return _MyCard(surahs);
        if (i < header) return _ContinueCard(lastSurah!, last!.verse, onTap: () => _open(context, lastSurah));
        final s = surahs[i - header];
        final p = progress.of(s.number);
        final done = p.memorized == s.ayahCount;
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
          leading: SizedBox(
            width: 40,
            child: Center(
              child: done
                  ? Icon(Icons.check_circle, color: theme.colorScheme.primary, semanticLabel: '${s.number}, memorized')
                  : Text('${s.number}', style: theme.textTheme.titleSmall),
            ),
          ),
          title: Text(s.englishName, style: theme.textTheme.titleMedium),
          subtitle: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: '${s.meaning} · ${s.ayahCount} verses'),
                if (downloaded.containsKey((surah: s.number, reciter: reciter)))
                  WidgetSpan(
                    alignment: PlaceholderAlignment.middle,
                    child: Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: Icon(
                        Icons.download_done,
                        size: 16,
                        color: theme.colorScheme.primary,
                        semanticLabel: 'Downloaded',
                      ),
                    ),
                  ),
                if (p.memorized + p.learning > 0)
                  TextSpan(
                    text: done ? '\nMemorized' : '\nMemorized ${p.memorized} / ${s.ayahCount}',
                    style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.w600),
                  ),
              ],
            ),
            style: theme.textTheme.bodySmall,
          ),
          trailing: Text(
            s.arabicName,
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontFamily: Fonts.arabic,
              fontSize: 18,
              letterSpacing: 0,
              color: theme.colorScheme.onSurface,
            ),
          ),
          onTap: () => _open(context, s),
        );
      },
    );
  }
}

class _ContinueCard extends ConsumerWidget {
  const _ContinueCard(this.surah, this.verse, {required this.onTap});
  final SurahInfo surah;
  final int verse;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final loaded = ref.watch(playbackProvider.select((s) => s.surah?.number == surah.number));
    final playing = ref.watch(playbackProvider.select((s) => s.playing));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
          title: Text(playing ? 'Now playing' : 'Continue listening', style: theme.textTheme.labelMedium),
          subtitle: Text(
            verse == 0 ? surah.englishName : '${surah.englishName} · verse $verse',
            style: theme.textTheme.titleMedium,
          ),
          // Before the surah is loaded there is nothing to resume in the
          // player, so the whole card opens the reader instead.
          trailing: loaded
              ? IconButton(
                  tooltip: playing ? 'Pause' : 'Play',
                  icon: Icon(playing ? Icons.pause_circle_filled : Icons.play_circle_fill, size: 36),
                  color: theme.colorScheme.primary,
                  onPressed: ref.read(playbackProvider.notifier).togglePlay,
                )
              : const Icon(Icons.chevron_right),
          onTap: onTap,
        ),
      ),
    );
  }
}

/// The way into the surahs being memorized and your saved verses.
class _MyCard extends ConsumerWidget {
  const _MyCard(this.surahs);
  final List<SurahInfo> surahs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final my = ref.watch(myMemorizationProvider);
    final groups = groupMemorizing(ref.watch(progressProvider), my, {for (final s in surahs) s.number: s.ayahCount});
    final names = {for (final s in surahs) s.number: s.englishName};
    final now = [for (final e in groups.now.take(3)) names[e.surah] ?? 'Surah ${e.surah}'];
    final parts = [
      if (groups.now.isNotEmpty) 'Memorizing ${now.join(', ')}${groups.now.length > 3 ? '…' : ''}',
      if (my.items.isNotEmpty) my.items.length == 1 ? '1 saved passage' : '${my.items.length} saved passages',
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
          leading: Icon(Icons.bookmarks_outlined, color: theme.colorScheme.primary),
          title: Text('My memorization', style: theme.textTheme.titleMedium),
          subtitle: Text(
            parts.isEmpty ? 'The surahs you are memorizing and the verses you save' : parts.join(' · '),
            style: theme.textTheme.bodySmall,
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () =>
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MyMemorizationScreen())),
        ),
      ),
    );
  }
}

/// The way into the special ayat and surahs.
class _SpecialCard extends StatelessWidget {
  const _SpecialCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
          leading: Icon(Icons.auto_awesome_outlined, color: theme.colorScheme.primary),
          title: Text('Special verses', style: theme.textTheme.titleMedium),
          subtitle: Text(
            'Ayat al-Kursi, the first ten of al-Kahf, the end of al-Baqarah and more, with their hadith',
            style: theme.textTheme.bodySmall,
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SpecialListScreen())),
        ),
      ),
    );
  }
}

class LoadError extends StatelessWidget {
  const LoadError(this.message, {super.key, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}
