import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/providers.dart';
import '../../data/models.dart';
import '../../player/audio_cache.dart';
import 'downloads.dart';

/// Shows whether a surah is downloaded in the chosen reciter, and opens the
/// sheet to download or delete it.
class DownloadButton extends ConsumerWidget {
  const DownloadButton(this.surah, {super.key});
  final SurahInfo surah;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final key = (surah: surah.number, reciter: ref.watch(reciterProvider).id);
    final done = ref.watch(downloadsProvider.select((d) => d.done.containsKey(key)));
    final active = ref.watch(downloadsProvider.select((d) => d.active[key]));
    final (tooltip, icon) = switch (active) {
      _ when done => ('Downloaded', Icon(Icons.download_done, color: scheme.primary)),
      null => ('Download surah', const Icon(Icons.download_outlined)),
      DownloadProgress(error: _?) => ('Download stopped', Icon(Icons.error_outline, color: scheme.error)),
      DownloadProgress(:final done, :final total) => (
        'Downloading',
        SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(strokeWidth: 2.5, value: done == 0 ? null : done / total),
        ),
      ),
    };
    return IconButton(tooltip: tooltip, icon: icon, onPressed: () => showDownloadSheet(context, surah));
  }
}

Future<void> showDownloadSheet(BuildContext context, SurahInfo surah) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _DownloadSheet(surah),
);

typedef _Size = ({int needed, int used});

class _DownloadSheet extends ConsumerStatefulWidget {
  const _DownloadSheet(this.surah);
  final SurahInfo surah;

  @override
  ConsumerState<_DownloadSheet> createState() => _DownloadSheetState();
}

class _DownloadSheetState extends ConsumerState<_DownloadSheet> {
  Future<_Size>? _size;
  List<Verse>? _sizeOf;

  /// About how much [verses] take, worked out once per opening.
  Future<_Size> _sizeFor(List<Verse> verses) {
    if (identical(_sizeOf, verses)) return _size!;
    _sizeOf = verses;
    return _size = () async {
      final cache = ref.read(audioCacheProvider);
      final (arabic, voice, used) = await (
        cache.estimate([for (final v in verses) v.arabicAudio]),
        cache.estimate([for (final v in verses) v.translationAudio]),
        ref.read(downloadsProvider.notifier).used(),
      ).wait;
      return (needed: arabic + voice, used: used);
    }();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surah = widget.surah;
    final reciter = ref.watch(reciterProvider);
    final key = (surah: surah.number, reciter: reciter.id);
    final downloads = ref.watch(downloadsProvider);
    final controller = ref.read(downloadsProvider.notifier);
    final done = downloads.done[key];
    final active = downloads.active[key];

    final List<Widget> body;
    if (done != null) {
      body = [
        Text('Downloaded · ${sizeLabel(done.bytes)}. It plays without a connection.'),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          icon: const Icon(Icons.delete_outline),
          label: const Text('Delete download'),
          onPressed: () {
            controller.delete([key]);
            Navigator.of(context).pop();
          },
        ),
      ];
    } else if (active != null && active.error == null) {
      body = [
        Text(active.done == 0 ? 'Waiting to start…' : 'Downloaded ${active.done} of ${active.total} recordings'),
        const SizedBox(height: 12),
        LinearProgressIndicator(
          value: active.done == 0 ? null : active.done / active.total,
          backgroundColor: theme.colorScheme.outline,
        ),
        const SizedBox(height: 8),
        Text('Keep the app open until it finishes.', style: theme.textTheme.bodySmall),
        const SizedBox(height: 16),
        OutlinedButton(onPressed: () => controller.cancel(key), child: const Text('Cancel download')),
      ];
    } else {
      body = _offer(theme, key, active?.error);
    }

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(surah.englishName, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(
              'Arabic by ${reciter.name}, ${Config.translationLanguage} by ${Config.translationVoiceName}',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            ...body,
          ],
        ),
      ),
    );
  }

  /// The size and the download button, or why it cannot be downloaded.
  List<Widget> _offer(ThemeData theme, DownloadKey key, String? error) {
    final loaded = ref.watch(versesProvider(widget.surah.number));
    // While the reciter changes, the verses are still the last one's.
    final verses = loaded.isLoading || loaded.hasError ? null : loaded.value;
    if (loaded.hasError && !loaded.isLoading) return [Text('${loaded.error}')];
    if (verses == null) return const [Center(child: CircularProgressIndicator())];
    final limit = ref.read(downloadsProvider.notifier).limit;
    return [
      if (error != null) ...[Text(error, style: TextStyle(color: theme.colorScheme.error)), const SizedBox(height: 12)],
      FutureBuilder<_Size>(
        future: _sizeFor(verses),
        builder: (context, snapshot) {
          final size = snapshot.data;
          final fits = size != null && size.used + size.needed <= limit;
          final String text;
          if (snapshot.hasError) {
            text = 'Could not check the size. Check your connection.';
          } else if (size == null) {
            text = 'Checking the size…';
          } else if (fits) {
            text =
                'About ${sizeLabel(size.needed)}. Downloads use ${sizeLabel(size.used)} of ${sizeLabel(limit)} so far.';
          } else {
            text =
                'This needs about ${sizeLabel(size.needed)}, but only ${sizeLabel((limit - size.used).clamp(0, limit))} '
                'of ${sizeLabel(limit)} is left. Delete a download first.';
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(text),
              const SizedBox(height: 16),
              if (snapshot.hasError)
                OutlinedButton(onPressed: () => setState(() => _sizeOf = null), child: const Text('Try again'))
              else
                FilledButton.icon(
                  icon: const Icon(Icons.download),
                  label: const Text('Download'),
                  onPressed: fits ? () => ref.read(downloadsProvider.notifier).start(key, verses) : null,
                ),
            ],
          );
        },
      ),
    ];
  }
}
