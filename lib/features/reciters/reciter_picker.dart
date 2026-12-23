import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import '../../core/providers.dart';

/// An app bar button that opens the list of reciters.
class ReciterButton extends ConsumerWidget {
  const ReciterButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return IconButton(
      tooltip: 'Reciter: ${ref.watch(reciterProvider).name}',
      icon: const Icon(Icons.record_voice_over_outlined),
      onPressed: () => showReciterPicker(context),
    );
  }
}

Future<void> showReciterPicker(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const _ReciterSheet(),
  );
}

class _ReciterSheet extends ConsumerWidget {
  const _ReciterSheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final current = ref.watch(reciterProvider);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      maxChildSize: 0.9,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text('Reciter', style: theme.textTheme.titleLarge),
            ),
          ),
          Expanded(
            child: ListView(
              controller: scroll,
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                for (final r in Config.reciters)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    title: Text(r.name),
                    selected: r.id == current.id,
                    trailing: r.id == current.id ? Icon(Icons.check, color: theme.colorScheme.primary) : null,
                    onTap: () {
                      if (r.id != current.id) ref.read(reciterProvider.notifier).select(r);
                      Navigator.of(context).pop();
                    },
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
