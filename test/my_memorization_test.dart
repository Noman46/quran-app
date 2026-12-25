import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_app/core/progress.dart';
import 'package:quran_app/core/providers.dart';
import 'package:quran_app/data/local_store.dart';
import 'package:quran_app/data/models.dart';
import 'package:quran_app/features/my/my_memorization.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<ProviderContainer> _container() async {
  final prefs = await SharedPreferences.getInstance();
  return ProviderContainer(overrides: [localStoreProvider.overrideWithValue(LocalStore(prefs))]);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('saved verses are kept across launches, edited, deleted and restored', () async {
    final c = await _container();
    final my = c.read(myMemorizationProvider.notifier);
    final a = my.add(surah: 55, from: 10, to: 11, name: 'Ar-Rahman 10–11', note: 'Love these');
    my.add(surah: 2, from: 255, to: 255, name: 'Ayat al-Kursi');

    final again = await _container();
    final items = again.read(myMemorizationProvider).items;
    expect(items.map((i) => i.name), ['Ayat al-Kursi', 'Ar-Rahman 10–11']);
    expect(items.last.note, 'Love these');
    expect(items.last.length, 2);

    my.update(a.copyWith(to: 13, name: 'Ar-Rahman 10–13'));
    expect(c.read(myMemorizationProvider).items.last.to, 13);

    my.remove(a.id);
    expect(c.read(myMemorizationProvider).items, hasLength(1));
    my.restore(a, 1);
    expect(c.read(myMemorizationProvider).items.last.id, a.id);
  });

  test('memorizing now lists surahs in progress, most recent first; done ones apart', () async {
    final c = await _container();
    final progress = c.read(progressProvider.notifier);
    final my = c.read(myMemorizationProvider.notifier);
    progress.set(67, [1, 2], MemoryStatus.memorized);
    my.touch(67, at: DateTime(2026, 1, 1));
    progress.set(112, [1, 2, 3, 4], MemoryStatus.memorized);
    progress.set(18, [1], MemoryStatus.learning);
    my.touch(18, at: DateTime(2026, 1, 2));

    final counts = {67: 30, 112: 4, 18: 110};
    var g = groupMemorizing(c.read(progressProvider), c.read(myMemorizationProvider), counts);
    expect(g.now.map((e) => e.surah), [18, 67]);
    expect(g.now.last.progress, (memorized: 2, learning: 0));
    expect(g.done.map((e) => e.surah), [112]);

    // Marking a verse brings a surah to the top.
    progress.set(67, [3], MemoryStatus.learning);
    g = groupMemorizing(c.read(progressProvider), c.read(myMemorizationProvider), counts);
    expect(g.now.map((e) => e.surah), [67, 18]);

    // Removed by hand, until worked on again.
    my.hide(18);
    g = groupMemorizing(c.read(progressProvider), c.read(myMemorizationProvider), counts);
    expect(g.now.map((e) => e.surah), [67]);
    progress.set(18, [2], MemoryStatus.learning);
    g = groupMemorizing(c.read(progressProvider), c.read(myMemorizationProvider), counts);
    expect(g.now.map((e) => e.surah), [18, 67]);

    // Clearing progress does not count as working on it.
    final before = c.read(myMemorizationProvider).activity[67];
    progress.set(67, [3], null);
    expect(c.read(myMemorizationProvider).activity[67], before);
  });

  test('opens at the first verse not yet memorized', () {
    final p = {
      55: {10: MemoryStatus.memorized, 11: MemoryStatus.learning},
    };
    expect(firstNotMemorized(p, 55, 10, 13), 11);
    expect(firstNotMemorized(p, 55, 1, 78), 1);
    expect(
      firstNotMemorized(
        {
          55: {10: MemoryStatus.memorized},
        },
        55,
        10,
        10,
      ),
      10,
    );
  });
}
