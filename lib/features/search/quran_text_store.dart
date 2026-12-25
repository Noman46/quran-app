import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/config.dart';
import '../../core/providers.dart';
import 'search_engine.dart';

/// The Quran's text for searching. Downloaded once, the first time search
/// needs it (about 3 MB), then kept on the device, so search works offline.
final quranTextProvider = FutureProvider<QuranText>((ref) async {
  final dir = await getApplicationSupportDirectory();
  final file = File('${dir.path}/quran_text_v1.json');
  if (await file.exists()) {
    try {
      final path = file.path;
      return await Isolate.run(
        () => QuranText.fromCompact(jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>),
      );
    } on Object {
      // A damaged copy: fetch it again.
      await file.delete();
    }
  }
  final api = ref.read(quranApiProvider);
  final (en, ar) = await (api.fetchEdition(Config.translationText), api.fetchEdition(Config.searchArabicText)).wait;
  final path = file.path;
  return Isolate.run(() {
    final text = QuranText.fromEditions(en, ar);
    File(path).writeAsStringSync(jsonEncode(text.toCompact()));
    return text;
  });
});

/// Recent searches, newest first, at most [max].
final recentSearchesProvider = NotifierProvider<RecentSearches, List<String>>(RecentSearches.new);

class RecentSearches extends Notifier<List<String>> {
  static const max = 8;

  @override
  List<String> build() => ref.read(localStoreProvider).recentSearches;

  void add(String query) {
    final q = query.trim();
    if (q.length < 2) return;
    _set([q, ...state.where((s) => s.toLowerCase() != q.toLowerCase())].take(max).toList());
  }

  void remove(String query) => _set([...state.where((s) => s != query)]);

  void clear() => _set([]);

  void _set(List<String> v) {
    ref.read(localStoreProvider).recentSearches = v;
    state = v;
  }
}
