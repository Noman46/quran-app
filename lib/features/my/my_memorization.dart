import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/progress.dart';
import '../../core/providers.dart';
import '../../data/models.dart';

/// Verses you saved as your own, e.g. Ar-Rahman 55:10–11, to listen to and
/// memorize on their own.
class MyVerses {
  const MyVerses({
    required this.id,
    required this.surah,
    required this.from,
    required this.to,
    required this.name,
    this.note = '',
  });

  final String id;
  final int surah;
  final int from;
  final int to;
  final String name;

  /// Why these verses matter to you; may be empty.
  final String note;

  int get length => to - from + 1;

  MyVerses copyWith({int? from, int? to, String? name, String? note}) => MyVerses(
    id: id,
    surah: surah,
    from: from ?? this.from,
    to: to ?? this.to,
    name: name ?? this.name,
    note: note ?? this.note,
  );

  Map<String, dynamic> toJson() => {'id': id, 'surah': surah, 'from': from, 'to': to, 'name': name, 'note': note};

  factory MyVerses.fromJson(Map<String, dynamic> j) => MyVerses(
    id: j['id'] as String,
    surah: j['surah'] as int,
    from: j['from'] as int,
    to: j['to'] as int,
    name: j['name'] as String,
    note: j['note'] as String? ?? '',
  );
}

/// What "My memorization" keeps: your saved verses, when each surah was last
/// worked on, and the surahs you took off "Memorizing now".
class MyMemorization {
  const MyMemorization({required this.items, required this.activity, required this.hidden});
  final List<MyVerses> items;

  /// Surah number to when it was last worked on (milliseconds since epoch).
  final Map<int, int> activity;
  final Set<int> hidden;
}

final myMemorizationProvider = NotifierProvider<MyMemorizationController, MyMemorization>(MyMemorizationController.new);

class MyMemorizationController extends Notifier<MyMemorization> {
  @override
  MyMemorization build() {
    final store = ref.read(localStoreProvider);
    return MyMemorization(
      items: [for (final j in store.myVerses) MyVerses.fromJson(j)],
      activity: store.activity,
      hidden: store.hiddenNow,
    );
  }

  void _save({List<MyVerses>? items, Map<int, int>? activity, Set<int>? hidden}) {
    final store = ref.read(localStoreProvider);
    if (items != null) store.myVerses = [for (final i in items) i.toJson()];
    if (activity != null) store.activity = activity;
    if (hidden != null) store.hiddenNow = hidden;
    state = MyMemorization(
      items: items ?? state.items,
      activity: activity ?? state.activity,
      hidden: hidden ?? state.hidden,
    );
  }

  /// Notes that [surah] was just worked on, which puts it back on
  /// "Memorizing now" if it was taken off.
  void touch(int surah, {DateTime? at}) {
    _save(
      activity: {...state.activity, surah: (at ?? DateTime.now()).millisecondsSinceEpoch},
      hidden: state.hidden.contains(surah) ? ({...state.hidden}..remove(surah)) : null,
    );
  }

  /// Takes [surah] off "Memorizing now" until it is worked on again.
  void hide(int surah) => _save(hidden: {...state.hidden, surah});

  MyVerses add({required int surah, required int from, required int to, required String name, String note = ''}) {
    final item = MyVerses(
      id: '${DateTime.now().microsecondsSinceEpoch}',
      surah: surah,
      from: from,
      to: to,
      name: name,
      note: note,
    );
    _save(items: [item, ...state.items]);
    return item;
  }

  void update(MyVerses item) => _save(items: [for (final i in state.items) i.id == item.id ? item : i]);

  void remove(String id) => _save(items: [...state.items.where((i) => i.id != id)]);

  /// Puts back a removed [item] at [index].
  void restore(MyVerses item, int index) =>
      _save(items: [...state.items]..insert(index.clamp(0, state.items.length), item));
}

typedef NowEntry = ({int surah, SurahProgress progress});

/// The surahs being memorized now, most recently worked on first, and those
/// fully memorized. A surah is being memorized when some of its verses are
/// marked and not all of them are memorized, unless you took it off.
({List<NowEntry> now, List<NowEntry> done}) groupMemorizing(
  Map<int, Map<int, MemoryStatus>> progress,
  MyMemorization my,
  Map<int, int> ayahCounts,
) {
  final now = <NowEntry>[], done = <NowEntry>[];
  for (final surah in progress.keys) {
    final p = progress.of(surah);
    if (p.memorized + p.learning == 0) continue;
    final count = ayahCounts[surah];
    if (count != null && p.memorized >= count) {
      done.add((surah: surah, progress: p));
    } else if (!my.hidden.contains(surah)) {
      now.add((surah: surah, progress: p));
    }
  }
  int recent(NowEntry a, NowEntry b) {
    final byTime = (my.activity[b.surah] ?? 0).compareTo(my.activity[a.surah] ?? 0);
    return byTime != 0 ? byTime : a.surah.compareTo(b.surah);
  }

  now.sort(recent);
  done.sort(recent);
  return (now: now, done: done);
}

/// The first verse of [surah] from [first] to [last] not yet memorized, or
/// [first] when all are.
int firstNotMemorized(Map<int, Map<int, MemoryStatus>> progress, int surah, int first, int last) {
  final p = progress[surah] ?? const {};
  for (var v = first; v <= last; v++) {
    if (p[v] != MemoryStatus.memorized) return v;
  }
  return first;
}
