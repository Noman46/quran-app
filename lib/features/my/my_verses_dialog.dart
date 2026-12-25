import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../data/models.dart';
import 'my_memorization.dart';

/// Saves verses of [surah] to My verses, starting from [verse]; or, with
/// [editing], changes a saved item.
Future<void> showMyVersesDialog(
  BuildContext context,
  WidgetRef ref,
  SurahInfo surah, {
  int verse = 1,
  MyVerses? editing,
}) async {
  final saved = await showDialog<bool>(
    context: context,
    builder: (_) => _MyVersesDialog(surah, verse: verse, editing: editing),
  );
  if (saved == true && context.mounted && editing == null) {
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved to My verses')));
  }
}

String defaultName(SurahInfo surah, int from, int to) =>
    from == to ? '${surah.englishName} $from' : '${surah.englishName} $from–$to';

class _MyVersesDialog extends ConsumerStatefulWidget {
  const _MyVersesDialog(this.surah, {required this.verse, this.editing});
  final SurahInfo surah;
  final int verse;
  final MyVerses? editing;

  @override
  ConsumerState<_MyVersesDialog> createState() => _MyVersesDialogState();
}

class _MyVersesDialogState extends ConsumerState<_MyVersesDialog> {
  late int _from = widget.editing?.from ?? widget.verse;
  late int _to = widget.editing?.to ?? widget.verse;
  late final _name = TextEditingController(text: widget.editing?.name ?? defaultName(widget.surah, _from, _to));
  late final _note = TextEditingController(text: widget.editing?.note ?? '');

  /// Whether the name is still the one filled in, which then follows the
  /// range.
  late bool _autoName = widget.editing == null || widget.editing!.name == defaultName(widget.surah, _from, _to);

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  void _setRange(int from, int to) {
    setState(() {
      _from = from;
      _to = to;
      if (_autoName) _name.text = defaultName(widget.surah, from, to);
    });
  }

  void _save() {
    final name = _name.text.trim().isEmpty ? defaultName(widget.surah, _from, _to) : _name.text.trim();
    final note = _note.text.trim();
    final my = ref.read(myMemorizationProvider.notifier);
    final editing = widget.editing;
    if (editing == null) {
      my.add(surah: widget.surah.number, from: _from, to: _to, name: name, note: note);
    } else {
      my.update(editing.copyWith(from: _from, to: _to, name: name, note: note));
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final count = widget.surah.ayahCount;
    DropdownMenuItem<int> item(int v) => DropdownMenuItem(value: v, child: Text('$v'));
    return AlertDialog(
      title: Text(widget.editing == null ? 'Save to My verses' : 'Edit My verses'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.surah.englishName, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<int>(
                    initialValue: _from,
                    decoration: const InputDecoration(labelText: 'From verse'),
                    menuMaxHeight: 320,
                    items: [for (var v = 1; v <= count; v++) item(v)],
                    onChanged: (v) => _setRange(v!, _to < v ? v : _to),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: DropdownButtonFormField<int>(
                    key: ValueKey('to$_from'),
                    initialValue: _to,
                    decoration: const InputDecoration(labelText: 'To verse'),
                    menuMaxHeight: 320,
                    items: [for (var v = _from; v <= count; v++) item(v)],
                    onChanged: (v) => _setRange(_from, v!),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Name'),
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => _autoName = false,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              decoration: const InputDecoration(
                labelText: 'Note (optional)',
                hintText: 'Why these verses matter to you',
              ),
              textCapitalization: TextCapitalization.sentences,
              minLines: 1,
              maxLines: 4,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
