import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../data/local_store.dart';
import '../data/models.dart';
import '../data/quran_api.dart';
import 'config.dart';

final localStoreProvider = Provider<LocalStore>((ref) => throw UnimplementedError('override in main'));

final quranApiProvider = Provider<QuranApi>((ref) => QuranApi(null, getApplicationSupportDirectory));

final surahsProvider = FutureProvider<List<SurahInfo>>((ref) => ref.watch(quranApiProvider).fetchSurahs());

/// The chosen reciter, kept across launches.
final reciterProvider = NotifierProvider<ReciterController, Reciter>(ReciterController.new);

class ReciterController extends Notifier<Reciter> {
  @override
  Reciter build() => Config.reciter(ref.read(localStoreProvider).reciter);

  void select(Reciter r) {
    ref.read(localStoreProvider).reciter = r.id;
    state = r;
  }
}

/// A surah's verses, with the audio of the chosen reciter.
final versesProvider = FutureProvider.family<List<Verse>, int>(
  (ref, surah) => ref.watch(quranApiProvider).fetchVerses(surah, reciter: ref.watch(reciterProvider).id),
);
