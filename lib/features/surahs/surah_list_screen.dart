import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/progress.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../player/playback_controller.dart';
import '../reader/reader_screen.dart';
import '../reciters/reciter_picker.dart';

class SurahListScreen extends ConsumerWidget {
  const SurahListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final surahs = ref.watch(surahsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Quran'), actions: const [ReciterButton(), SizedBox(width: 4)]),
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
    final header = lastSurah == null ? 0 : 1;
    final progress = ref.watch(progressProvider);

    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 24),
      itemCount: surahs.length + header,
      separatorBuilder: (_, i) => i < header ? const SizedBox.shrink() : const Divider(height: 1, indent: 72),
      itemBuilder: (context, i) {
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
            TextSpan(children: [
              TextSpan(text: '${s.meaning} · ${s.ayahCount} verses'),
              if (p.memorized + p.learning > 0)
                TextSpan(
                  text: done ? '\nMemorized' : '\nMemorized ${p.memorized} / ${s.ayahCount}',
                  style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.w600),
                ),
            ]),
            style: theme.textTheme.bodySmall,
          ),
          trailing: Text(
            s.arabicName,
            textDirection: TextDirection.rtl,
            style: TextStyle(fontFamily: Fonts.arabic, fontSize: 18, letterSpacing: 0, color: theme.colorScheme.onSurface),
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
