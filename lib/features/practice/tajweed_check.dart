import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../core/providers.dart';

/// Checks a recorded verse with the tajweed service (tajweed_server/ in this
/// repository), which runs the Tajweed v2 model (Hisnlabs/tajweed-v2) and its
/// rule engine. The model hears how the verse was recited; which verse it is
/// comes from the app.

/// A remark about one word. A "jali" remark is a clear mistake (another
/// letter, vowel or sound); a "khafi" one is a finer point of tajweed, such as
/// the length of a madd.
class TajweedNote {
  const TajweedNote({required this.message, required this.clear});
  final String message;
  final bool clear;
}

class TajweedWord {
  const TajweedWord({required this.word, required this.ok, required this.notes, required this.madd});
  final String word;
  final bool ok;
  final List<TajweedNote> notes;

  /// The madds heard in the word, other than the natural one, e.g. "Madd
  /// munfasil: 4 counts".
  final List<String> madd;

  bool get clearMistake => notes.any((n) => n.clear);
}

class TajweedResult {
  const TajweedResult(this.words);
  final List<TajweedWord> words;

  bool get silent => words.isEmpty;
  int get remarked => words.where((w) => !w.ok).length;
}

class TajweedCheckException implements Exception {
  TajweedCheckException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Where the tajweed service is: the address set in the app, else the online
/// checker (tajweed_server/, deployed on Render's free plan).
final tajweedServerProvider = NotifierProvider<TajweedServerController, String>(TajweedServerController.new);

class TajweedServerController extends Notifier<String> {
  static const port = 8765;
  static const fallback = 'https://tajweed-checker.onrender.com';

  @override
  String build() => ref.read(localStoreProvider).tajweedServer ?? fallback;

  /// Sets the address; empty goes back to the default.
  void set(String address) {
    var a = address.trim();
    while (a.endsWith('/')) {
      a = a.substring(0, a.length - 1);
    }
    if (a.isNotEmpty && !a.startsWith('http')) a = 'http://$a';
    // A computer on the network (plain http, no port given) runs it on 8765.
    if (a.startsWith('http://') && !a.substring(7).contains(':')) a = '$a:$port';
    ref.read(localStoreProvider).tajweedServer = a.isEmpty ? null : a;
    state = a.isEmpty ? fallback : a;
  }
}

Future<TajweedResult> checkTajweed({
  required String server,
  required String recording,
  required int surah,
  required int verse,
  String lang = 'en',
}) async {
  final req = http.MultipartRequest('POST', Uri.parse('$server/check'))
    ..fields['surah'] = '$surah'
    ..fields['ayah'] = '$verse'
    ..fields['lang'] = lang
    ..files.add(await http.MultipartFile.fromPath('audio', recording));
  final http.Response res;
  try {
    // The free online checker sleeps when unused and takes about a minute to
    // wake up, so allow for that.
    res = await http.Response.fromStream(await req.send().timeout(const Duration(seconds: 150)));
  } on Exception {
    throw TajweedCheckException('Could not reach the tajweed checker at $server.');
  }
  final body = jsonDecode(utf8.decode(res.bodyBytes));
  if (res.statusCode != 200) {
    throw TajweedCheckException(
      body is Map && body['detail'] is String ? body['detail'] as String : 'The check failed (${res.statusCode}).',
    );
  }
  return TajweedResult([
    for (final w in (body['words'] as List).cast<Map<String, dynamic>>())
      TajweedWord(
        word: w['word'] as String,
        ok: w['ok'] as bool,
        notes: [
          for (final n in (w['notes'] as List).cast<Map<String, dynamic>>())
            TajweedNote(message: n['message'] as String, clear: n['severity'] == 'jali'),
        ],
        madd: [for (final m in (w['madd'] as List).cast<Map<String, dynamic>>()) '${m['name']}: ${m['counts']} counts'],
      ),
  ]);
}
