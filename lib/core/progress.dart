import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import 'providers.dart';

/// Memorization progress of every surah: surah number to (verse number to
/// status). Only numbered verses count; the opening Bismillah does not.
final progressProvider = NotifierProvider<ProgressController, Map<int, Map<int, MemoryStatus>>>(
  ProgressController.new,
);

class ProgressController extends Notifier<Map<int, Map<int, MemoryStatus>>> {
  static const _surahCount = 114;

  @override
  Map<int, Map<int, MemoryStatus>> build() {
    final store = ref.read(localStoreProvider);
    return {
      for (var s = 1; s <= _surahCount; s++)
        if (store.progress(s) case final p when p.isNotEmpty) s: p,
    };
  }

  /// Sets [verses] of [surah] to [status], or clears them when null.
  void set(int surah, Iterable<int> verses, MemoryStatus? status) {
    final updated = {...?state[surah]};
    for (final v in verses) {
      if (v <= 0) continue;
      if (status == null) {
        updated.remove(v);
      } else {
        updated[v] = status;
      }
    }
    ref.read(localStoreProvider).saveProgress(surah, updated);
    state = {...state, surah: updated}..removeWhere((_, p) => p.isEmpty);
  }

  /// Moves a verse on: not started, learning, memorized, then back.
  void cycle(int surah, int verse) {
    final next = switch (state[surah]?[verse]) {
      null => MemoryStatus.learning,
      MemoryStatus.learning => MemoryStatus.memorized,
      MemoryStatus.memorized => null,
    };
    set(surah, [verse], next);
  }
}

typedef SurahProgress = ({int memorized, int learning});

extension SurahProgressOf on Map<int, Map<int, MemoryStatus>> {
  SurahProgress of(int surah) {
    final p = this[surah] ?? const {};
    final memorized = p.values.where((s) => s == MemoryStatus.memorized).length;
    return (memorized: memorized, learning: p.length - memorized);
  }
}
