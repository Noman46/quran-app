import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/progress.dart';
import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../reader/reader_screen.dart';
import 'special_data.dart';
import 'special_list_screen.dart';

/// One special passage: what the hadith say about it, and its verses to
/// read, listen to and memorize.
class PassageScreen extends ConsumerWidget {
  const PassageScreen(this.passage, {super.key});
  final Passage passage;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final surahs = ref.watch(surahsProvider).value ?? const <SurahInfo>[];
    final progress = ref.watch(progressProvider);
    final p = passage;

    Widget heading(String text) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Text(text, style: theme.textTheme.titleMedium?.copyWith(color: theme.colorScheme.primary)),
    );

    return Scaffold(
      appBar: AppBar(title: Text(p.title)),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(locationOf(p, surahs), style: theme.textTheme.bodyMedium),
                if (p.singledOutFor.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final tag in p.singledOutFor.split(';'))
                        Chip(label: Text(_capitalized(tag.trim())), visualDensity: VisualDensity.compact),
                    ],
                  ),
                ],
                if (p.short.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(p.short, style: theme.textTheme.bodyLarge),
                ],
              ],
            ),
          ),
          heading(p.segments.length == 1 ? 'The verses' : 'The verses, in ${p.segments.length} parts'),
          for (final s in p.segments)
            _SegmentCard(
              segment: s,
              surah: surahs.where((x) => x.number == s.surah).firstOrNull,
              label: segmentLabel(s, surahs),
              memorized: progress.ofVerses(s.surah, s.from, s.to).memorized,
              title: p.segments.length == 1 ? p.title : null,
            ),
          heading(p.hadiths.length == 1 ? 'What the hadith says' : 'What the hadith say'),
          for (final h in p.hadiths) _HadithCard(h),
          if (p.keepExact.isNotEmpty) ...[
            heading('Points to keep exact'),
            for (final point in p.keepExact) _Bullet(point),
          ],
          if (p.otherReports.isNotEmpty) ...[
            heading('Other reports, not the evidence'),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Well known, but scholars differ on them or they could not be checked at the source. '
                'Shown with their status only.',
                style: theme.textTheme.bodySmall,
              ),
            ),
            for (final r in p.otherReports) _OtherReportCard(r),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
            child: Text(
              'Hadith numbers follow sunnah.com. The hadith translations were prepared for this collection and are '
              'awaiting review by a qualified translator.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentCard extends StatelessWidget {
  const _SegmentCard({
    required this.segment,
    required this.surah,
    required this.label,
    required this.memorized,
    required this.title,
  });
  final Segment segment;
  final SurahInfo? surah;
  final String label;
  final int memorized;

  /// Title for the reader; null to use the verses' own label.
  final String? title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = segment;
    final done = memorized == s.length;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
        leading: Icon(
          done ? Icons.check_circle : Icons.menu_book_outlined,
          color: done ? theme.colorScheme.primary : null,
        ),
        title: Text(label, style: theme.textTheme.titleMedium),
        subtitle: Text(
          '${s.length == 1 ? '1 verse' : '${s.length} verses'}'
          '${memorized > 0 ? ' · memorized $memorized / ${s.length}' : ''}\n'
          'Read, listen and memorize',
          style: theme.textTheme.bodySmall,
        ),
        trailing: const Icon(Icons.play_circle_outline, size: 32),
        onTap: surah == null
            ? null
            : () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ReaderScreen(surah: surah!, only: (first: s.from, last: s.to), title: title ?? label),
                ),
              ),
      ),
    );
  }
}

class _HadithCard extends StatelessWidget {
  const _HadithCard(this.hadith);
  final Hadith hadith;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h = hadith;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(h.ref, style: theme.textTheme.titleSmall),
            const SizedBox(height: 2),
            Text(h.grade, style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.primary)),
            const SizedBox(height: 10),
            Text(h.translation, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 8),
            Text(h.narrator, style: theme.textTheme.bodySmall),
            for (final n in h.notes) ...[const SizedBox(height: 8), Text('Note: $n', style: theme.textTheme.bodySmall)],
            Theme(
              // No divider lines around the expandable Arabic text.
              data: theme.copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('Arabic text', style: theme.textTheme.labelLarge),
                childrenPadding: const EdgeInsets.only(bottom: 8),
                children: [
                  Text(
                    h.arabic,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontFamily: Fonts.arabic,
                      fontSize: 20,
                      height: 1.9,
                      letterSpacing: 0,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('Read on sunnah.com'),
                onPressed: () => openLink(h.url),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OtherReportCard extends StatelessWidget {
  const _OtherReportCard(this.report);
  final OtherReport report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final r = report;
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      color: theme.colorScheme.surfaceContainerHighest,
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          title: Text(r.title, style: theme.textTheme.titleSmall),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Status: ${r.status}', style: theme.textTheme.bodySmall),
          ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(r.summary, style: theme.textTheme.bodyMedium),
            if (r.gradings.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Gradings', style: theme.textTheme.labelLarge),
              for (final g in r.gradings) _Bullet(g, inset: 0),
            ],
            for (final n in r.notes) ...[const SizedBox(height: 6), Text('Note: $n', style: theme.textTheme.bodySmall)],
            for (final l in r.links)
              TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, alignment: Alignment.centerLeft),
                onPressed: () => openLink(l.url),
                child: Text(l.label, textAlign: TextAlign.start),
              ),
          ],
        ),
      ),
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text, {this.inset = 16});
  final String text;
  final double inset;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyMedium;
    return Padding(
      padding: EdgeInsets.fromLTRB(inset, 3, inset, 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('•  ', style: style),
          Expanded(child: Text(text, style: style)),
        ],
      ),
    );
  }
}

String _capitalized(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
