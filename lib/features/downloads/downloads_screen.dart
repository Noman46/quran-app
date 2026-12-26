import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/providers.dart';
import '../../data/models.dart';
import '../../player/audio_cache.dart';
import '../reader/reader_screen.dart';
import '../surahs/surah_list_screen.dart' show LoadError;
import 'downloads.dart';

/// The surahs on the device to listen to offline, and the space they take.
class DownloadsScreen extends ConsumerWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final done = ref.watch(downloadsProvider.select((d) => d.done));
    return Scaffold(
      appBar: AppBar(
        title: const Text('Downloads'),
        actions: [
          if (done.isNotEmpty)
            IconButton(
              tooltip: 'Delete all downloads',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () => _deleteAll(context, ref, done.values),
            ),
        ],
      ),
      body: switch (ref.watch(surahsProvider)) {
        AsyncData(:final value) => _Body({for (final s in value) s.number: s}),
        AsyncError(:final error) => LoadError('$error', onRetry: () => ref.invalidate(surahsProvider)),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Future<void> _deleteAll(BuildContext context, WidgetRef ref, Iterable<SurahDownload> done) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete all downloads?'),
        content: Text(
          '${done.length == 1 ? '1 surah' : '${done.length} surahs'} will be removed from this device. '
          'You can download them again.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Delete all')),
        ],
      ),
    );
    if (sure == true) await ref.read(downloadsProvider.notifier).delete([for (final d in done) d.key]);
  }
}

class _Body extends ConsumerStatefulWidget {
  const _Body(this.surahs);
  final Map<int, SurahInfo> surahs;

  @override
  ConsumerState<_Body> createState() => _BodyState();
}

class _BodyState extends ConsumerState<_Body> {
  late Future<({int downloads, int total})> _space = _measure();

  Future<({int downloads, int total})> _measure() async =>
      (downloads: await ref.read(downloadsProvider.notifier).used(), total: await ref.read(audioCacheProvider).usage());

  void _refresh() {
    if (mounted) {
      setState(() {
        _space = _measure();
      });
    }
  }

  Future<void> _delete(DownloadKey key) async {
    await ref.read(downloadsProvider.notifier).delete([key]);
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final downloads = ref.watch(downloadsProvider);
    final controller = ref.read(downloadsProvider.notifier);
    ref.listen(downloadsProvider.select((d) => d.done), (_, _) => _refresh());
    final done = downloads.done.values.toList()..sort((a, b) => a.key.surah.compareTo(b.key.surah));
    String name(DownloadKey k) => widget.surahs[k.surah]?.englishName ?? 'Surah ${k.surah}';
    String reciter(DownloadKey k) => Config.reciter(k.reciter).name;

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        FutureBuilder(
          future: _space,
          builder: (context, snapshot) {
            final space = snapshot.data;
            final played = space == null ? 0 : space.total - space.downloads;
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    space == null ? '' : '${sizeLabel(space.total)} of ${sizeLabel(controller.limit)} used',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: space == null ? 0 : (space.total / controller.limit).clamp(0.0, 1.0),
                    backgroundColor: theme.colorScheme.outline,
                  ),
                  const SizedBox(height: 8),
                  if (played > 0)
                    Text(
                      'Downloads ${sizeLabel(space!.downloads)} · recently played ${sizeLabel(played)}, '
                      'removed by itself when room is needed',
                      style: theme.textTheme.bodySmall,
                    ),
                  if (played > 0)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () async {
                          await ref.read(audioCacheProvider).clear();
                          _refresh();
                        },
                        child: const Text('Clear recently played'),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
        for (final MapEntry(:key, value: p) in downloads.active.entries)
          ListTile(
            leading: p.error != null
                ? Icon(Icons.error_outline, color: theme.colorScheme.error)
                : SizedBox.square(
                    dimension: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.5, value: p.done == 0 ? null : p.done / p.total),
                  ),
            title: Text(name(key)),
            subtitle: Text(p.error ?? '${reciter(key)} · ${p.done == 0 ? 'waiting' : '${p.done} of ${p.total}'}'),
            trailing: IconButton(
              tooltip: p.error == null ? 'Cancel ${name(key)}' : 'Dismiss ${name(key)}',
              icon: const Icon(Icons.close),
              onPressed: () => controller.cancel(key),
            ),
          ),
        if (done.isEmpty && downloads.active.isEmpty)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Text(
              'No surahs downloaded yet. Open a surah and tap the download button beside '
              '“${Config.translationLanguage} voice” to listen without a connection.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        for (final d in done)
          ListTile(
            leading: Icon(Icons.download_done, color: theme.colorScheme.primary),
            title: Text(name(d.key)),
            subtitle: Text('${reciter(d.key)} · ${sizeLabel(d.bytes)}'),
            trailing: IconButton(
              tooltip: 'Delete ${name(d.key)}',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(d.key),
            ),
            onTap: () {
              final surah = widget.surahs[d.key.surah];
              if (surah == null) return;
              // It plays offline only in the reciter it was downloaded in.
              if (ref.read(reciterProvider).id != d.key.reciter) {
                ref.read(reciterProvider.notifier).select(Config.reciter(d.key.reciter));
              }
              Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => ReaderScreen(surah: surah)));
            },
          ),
      ],
    );
  }
}
