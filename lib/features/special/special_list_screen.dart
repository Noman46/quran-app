import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/progress.dart';
import '../../core/providers.dart';
import '../../data/models.dart';
import '../surahs/surah_list_screen.dart' show LoadError;
import 'passage_screen.dart';
import 'special_data.dart';

/// The special ayat and surahs of the Quran, as authentic hadith single them
/// out, each with its hadith and the means to memorize it.
class SpecialListScreen extends ConsumerWidget {
  const SpecialListScreen({super.key});

  static const _groups = {
    PassageGroup.ayat: 'Special ayat',
    PassageGroup.surahs: 'Special surahs',
    PassageGroup.duas: 'Supplications from the Quran',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(specialDataProvider);
    final surahs = ref.watch(surahsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Special verses'),
        actions: [
          if (data.value case final d?)
            IconButton(
              tooltip: 'About these hadith',
              icon: const Icon(Icons.info_outline),
              onPressed: () => showAboutSpecial(context, d),
            ),
        ],
      ),
      body: switch ((data, surahs)) {
        (AsyncData(value: final d), AsyncData(value: final s)) => _List(d, s),
        (AsyncError(:final error), _) => LoadError('$error', onRetry: () => ref.invalidate(specialDataProvider)),
        (_, AsyncError(:final error)) => LoadError('$error', onRetry: () => ref.invalidate(surahsProvider)),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _List extends ConsumerWidget {
  const _List(this.data, this.surahs);
  final SpecialData data;
  final List<SurahInfo> surahs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final progress = ref.watch(progressProvider);
    final rows = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Text(
          'Ayat and surahs that authentic hadith single out, with the hadith and their references. '
          'Memorize them here; progress is shared with the surahs.',
          style: theme.textTheme.bodyMedium,
        ),
      ),
    ];
    for (final MapEntry(key: group, value: heading) in SpecialListScreen._groups.entries) {
      final passages = data.passages.where((p) => p.group == group).toList();
      if (passages.isEmpty) continue;
      rows.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
          child: Text(heading, style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary)),
        ),
      );
      for (final p in passages) {
        final memorized = memorizedIn(progress, p);
        final done = memorized == p.verseCount;
        rows.add(
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            leading: Icon(
              done ? Icons.check_circle : Icons.auto_stories_outlined,
              color: done ? theme.colorScheme.primary : theme.colorScheme.onSurfaceVariant,
            ),
            title: Text(p.title, style: theme.textTheme.titleMedium),
            subtitle: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: locationOf(p, surahs)),
                  if (p.singledOutFor.isNotEmpty) TextSpan(text: '\n${p.singledOutFor}'),
                  if (memorized > 0)
                    TextSpan(
                      text: done ? '\nMemorized' : '\nMemorized $memorized / ${p.verseCount}',
                      style: TextStyle(color: theme.colorScheme.primary, fontWeight: FontWeight.w600),
                    ),
                ],
              ),
              style: theme.textTheme.bodySmall,
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => PassageScreen(p))),
          ),
        );
      }
    }
    rows.add(const SizedBox(height: 24));
    return ListView(children: rows);
  }
}

/// How many verses of [p] are memorized.
int memorizedIn(Map<int, Map<int, MemoryStatus>> progress, Passage p) =>
    p.segments.fold(0, (n, s) => n + progress.ofVerses(s.surah, s.from, s.to).memorized);

/// Where a passage is, e.g. "al-Baqarah 2:255", or its verses spelled out
/// when the report gives no location.
String locationOf(Passage p, List<SurahInfo> surahs) {
  if (p.subtitle.isNotEmpty) return p.subtitle;
  return p.segments.map((s) => segmentLabel(s, surahs)).join(', ');
}

String segmentLabel(Segment s, List<SurahInfo> surahs) {
  final name = surahs.where((x) => x.number == s.surah).firstOrNull?.englishName ?? 'Surah ${s.surah}';
  return s.from == s.to ? '$name ${s.surah}:${s.from}' : '$name ${s.surah}:${s.from}–${s.to}';
}

Future<void> openLink(String url) => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

/// Where the hadith come from, how they were checked, and the reports left
/// out.
Future<void> showAboutSpecial(BuildContext context, SpecialData data) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) {
      final theme = Theme.of(context);
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        maxChildSize: 0.95,
        builder: (context, scroll) => ListView(
          controller: scroll,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
          children: [
            Text('About these hadith', style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            const Text(
              'Only hadith in Sahih al-Bukhari or Sahih Muslim, or graded sahih or hasan with no grader calling them '
              'weak, are given as the evidence for a passage. Each hadith number, narrator and grade was checked on its '
              'sunnah.com page; numbers follow sunnah.com.\n\n'
              'The English translations of the hadith were prepared for this collection and compared with sunnah.com. '
              'They are awaiting review by a qualified translator. Reports on which scholars differ are shown only '
              'with their status, never as the evidence.\n\n'
              'This section reports what the sources say. It gives no religious rulings: ask a scholar.',
            ),
            const SizedBox(height: 20),
            Text('Widely quoted, but not used', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('Graded weak or fabricated by every grader listed.', style: theme.textTheme.bodySmall),
            for (final r in data.notUsed) ...[
              const SizedBox(height: 12),
              Text(r.title, style: theme.textTheme.titleSmall),
              Text(r.summary, style: theme.textTheme.bodyMedium),
              for (final l in r.links)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(onPressed: () => openLink(l.url), child: Text(l.label)),
                ),
            ],
          ],
        ),
      );
    },
  );
}
