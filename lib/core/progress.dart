import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models.dart';
import '../features/my/my_memorization.dart';
import 'providers.dart';

/// Memorization progress of every surah: surah number to (verse number to
/// status). Only numbered verses count; the opening Bismillah does not.
final progressProvider = NotifierProvider<ProgressController, Map<int, Map<int, MemoryStatus>>>(ProgressController.new);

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
    if (status != null) ref.read(myMemorizationProvider.notifier).touch(surah);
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

  /// The progress of verses [first] to [last] of [surah] only.
  SurahProgress ofVerses(int surah, int first, int last) {
    final p = this[surah] ?? const {};
    var memorized = 0, learning = 0;
    for (var v = first; v <= last; v++) {
      switch (p[v]) {
        case MemoryStatus.memorized:
          memorized++;
        case MemoryStatus.learning:
          learning++;
        case null:
      }
    }
    return (memorized: memorized, learning: learning);
  }
}
