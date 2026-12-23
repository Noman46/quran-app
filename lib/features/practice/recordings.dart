import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

/// Your own recitations, one per verse (the latest), kept on the device as
/// `recordings/<surah>_<verse>.m4a`.
final recordingsProvider = AsyncNotifierProvider<RecordingsController, Set<String>>(RecordingsController.new);

String recordingKey(int surah, int verse) => '${surah}_$verse';

class RecordingsController extends AsyncNotifier<Set<String>> {
  late Directory _dir;

  @override
  Future<Set<String>> build() async {
    _dir = Directory('${(await getApplicationDocumentsDirectory()).path}/recordings');
    await _dir.create(recursive: true);
    return {
      for (final f in _dir.listSync().whereType<File>())
        if (f.path.endsWith('.m4a')) f.uri.pathSegments.last.replaceAll('.m4a', ''),
    };
  }

  /// Where the recording of a verse is, or goes.
  Future<String> pathFor(int surah, int verse) async {
    await future;
    return '${_dir.path}/${recordingKey(surah, verse)}.m4a';
  }

  /// A file being recorded: only replaces the verse's recording once kept.
  Future<String> draftPathFor(int surah, int verse) async {
    await future;
    return '${_dir.path}/${recordingKey(surah, verse)}.draft.m4a';
  }

  /// Keeps a finished draft as the verse's recording.
  Future<void> keep(int surah, int verse) async {
    final draft = File(await draftPathFor(surah, verse));
    if (!draft.existsSync()) return;
    await draft.rename(await pathFor(surah, verse));
    state = AsyncData({...?state.value, recordingKey(surah, verse)});
  }

  Future<void> delete(int surah, int verse) async {
    final f = File(await pathFor(surah, verse));
    if (f.existsSync()) await f.delete();
    state = AsyncData({...?state.value}..remove(recordingKey(surah, verse)));
  }
}
