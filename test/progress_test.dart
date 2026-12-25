import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_app/core/progress.dart';
import 'package:quran_app/core/providers.dart';
import 'package:quran_app/data/local_store.dart';
import 'package:quran_app/data/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _container() async {
  final prefs = await SharedPreferences.getInstance();
  return ProviderContainer(overrides: [localStoreProvider.overrideWithValue(LocalStore(prefs))]);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('verses cycle through learning, memorized and back to not started', () async {
    final c = await _container();
    final p = c.read(progressProvider.notifier);
    p.cycle(67, 3);
    expect(c.read(progressProvider)[67], {3: MemoryStatus.learning});
    p.cycle(67, 3);
    expect(c.read(progressProvider)[67], {3: MemoryStatus.memorized});
    p.cycle(67, 3);
    expect(c.read(progressProvider)[67], isNull);
  });

  test('progress is counted per surah and kept across launches', () async {
    final c = await _container();
    c.read(progressProvider.notifier)
      ..set(67, [1, 2, 3, 4, 5], MemoryStatus.memorized)
      ..set(67, [6, 7], MemoryStatus.learning)
      ..set(67, [0], MemoryStatus.memorized); // The Bismillah never counts.
    expect(c.read(progressProvider).of(67), (memorized: 5, learning: 2));
    expect(c.read(progressProvider).of(1), (memorized: 0, learning: 0));

    // A fresh start reads the same progress back from storage.
    final again = await _container();
    expect(again.read(progressProvider).of(67), (memorized: 5, learning: 2));
  });

  test('progress of a passage counts only its verses', () async {
    final c = await _container();
    c.read(progressProvider.notifier)
      ..set(2, [254, 255, 256], MemoryStatus.memorized)
      ..set(2, [285], MemoryStatus.learning);
    final p = c.read(progressProvider);
    expect(p.ofVerses(2, 255, 255), (memorized: 1, learning: 0));
    expect(p.ofVerses(2, 285, 286), (memorized: 0, learning: 1));
    expect(p.ofVerses(18, 1, 10), (memorized: 0, learning: 0));
  });
}
