import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import '../core/config.dart';
import '../core/providers.dart';
import '../data/models.dart';
import '../features/my/my_memorization.dart';
import 'audio_cache.dart';
import 'media_buttons.dart';

typedef LastPosition = ({int surah, int verse});

/// A block of verses being memorized, as indexes into the surah's verses,
/// both ends included.
typedef VerseRange = ({int start, int end});

/// A block that has been played its chosen number of rounds, by verse number.
/// [at] tells one finish of the same block from the next.
typedef FinishedBlock = ({int surah, int firstVerse, int lastVerse, DateTime at});

class PlaybackState {
  const PlaybackState({
    this.surah,
    this.verses = const [],
    this.verseIndex = 0,
    this.inTranslation = false,
    this.playing = false,
    this.buffering = false,
    this.speed = 1.0,
    this.translationOn = true,
    this.blockTranslation = false,
    this.repeatCount = 1,
    this.recitation = 1,
    this.range,
    this.memorizing = false,
    this.stopAtEnd = false,
    this.blockRepeat = 3,
    this.round = 1,
    this.finished,
    this.last,
    this.error,
  });

  /// The surah loaded in the player, if any.
  final SurahInfo? surah;
  final List<Verse> verses;
  final int verseIndex;

  /// Whether the translation of the current verse is playing, rather than
  /// its Arabic.
  final bool inTranslation;
  final bool playing;
  final bool buffering;
  final double speed;

  /// Whether the translation is read aloud after each verse's Arabic.
  final bool translationOn;

  /// The same while memorizing a block, set apart: off by default.
  final bool blockTranslation;

  /// Whether the translation is being read aloud now.
  bool get speaksTranslation => memorizing ? blockTranslation : translationOn;

  /// How many times each verse's Arabic is recited before its translation:
  /// 1 is no repeat, 0 is without end.
  final int repeatCount;

  /// Which recitation of the current verse's Arabic is playing, from 1.
  final int recitation;

  bool get repeating => repeatCount != 1;

  /// The verses playback keeps to, if any: a block being memorized, or a
  /// passage being listened to (a special passage, played once).
  final VerseRange? range;

  /// Whether [range] is a block being memorized, with its rounds, rather than
  /// a passage played once.
  final bool memorizing;

  /// Whether playback stops when [range] is done, rather than playing on into
  /// the rest of the surah.
  final bool stopAtEnd;

  /// How many rounds the block is played before moving on: 0 is without end.
  final int blockRepeat;

  /// Which round of the block is playing, from 1.
  final int round;

  /// The block most recently played through all its rounds.
  final FinishedBlock? finished;

  bool inRange(int verseIndex) => range != null && verseIndex >= range!.start && verseIndex <= range!.end;

  /// Where listening last got to (verse number, not index), across launches.
  final LastPosition? last;
  final String? error;

  Verse? get verse => verseIndex < verses.length ? verses[verseIndex] : null;

  PlaybackState copyWith({
    SurahInfo? surah,
    List<Verse>? verses,
    int? verseIndex,
    bool? inTranslation,
    bool? playing,
    bool? buffering,
    double? speed,
    bool? translationOn,
    bool? blockTranslation,
    int? repeatCount,
    int? recitation,
    VerseRange? range,
    bool clearRange = false,
    bool? memorizing,
    bool? stopAtEnd,
    int? blockRepeat,
    int? round,
    FinishedBlock? finished,
    LastPosition? last,
    String? error,
    bool clearError = false,
  }) => PlaybackState(
    surah: surah ?? this.surah,
    verses: verses ?? this.verses,
    verseIndex: verseIndex ?? this.verseIndex,
    inTranslation: inTranslation ?? this.inTranslation,
    playing: playing ?? this.playing,
    buffering: buffering ?? this.buffering,
    speed: speed ?? this.speed,
    translationOn: translationOn ?? this.translationOn,
    blockTranslation: blockTranslation ?? this.blockTranslation,
    repeatCount: repeatCount ?? this.repeatCount,
    recitation: recitation ?? this.recitation,
    range: clearRange ? null : range ?? this.range,
    memorizing: clearRange ? false : memorizing ?? this.memorizing,
    stopAtEnd: clearRange ? false : stopAtEnd ?? this.stopAtEnd,
    blockRepeat: blockRepeat ?? this.blockRepeat,
    round: round ?? this.round,
    finished: finished ?? this.finished,
    last: last ?? this.last,
    error: clearError ? null : error ?? this.error,
  );
}

final playbackProvider = NotifierProvider<PlaybackController, PlaybackState>(PlaybackController.new);

/// One track of the playlist.
typedef _Track = ({int verse, bool translation, int recitation});

/// Plays a surah as a gapless playlist: Arabic 1, translation 1, Arabic 2,
/// translation 2, and so on; with the translation voice off, Arabic only.
///
/// Repeating a verse repeats its Arabic only, by putting its Arabic track in
/// the playlist that many times in a row. (Looping one track and counting
/// the loops does not work on iOS, which does not report them.) Repeating
/// without end loops the Arabic track (LoopMode.one), which needs no count.
///
/// The playlist holds a window of verses, not always the whole surah: a
/// surah with many repeats would be thousands of tracks, and iOS prepares
/// every track up front. When a window completes, the next one is loaded.
///
/// Memorizing a block of verses limits the windows to the block. While
/// rounds remain, a block that fits in the playlist loops as a whole
/// (LoopMode.all) and each wrap back to its first track counts a round; the
/// last round runs to the end of the playlist, and the player moves on to
/// the verse after the block. (A playlist that has completed is not used
/// again: on iOS it keeps reporting completed after a seek, so a second
/// completion would go unnoticed.) A block too big for the playlist starts
/// each round by loading its first window again.
class PlaybackController extends Notifier<PlaybackState> {
  late AudioPlayer _player;

  /// Most tracks put in the playlist at once.
  static const _maxTracks = 600;

  /// The tracks of the playlist, in order.
  List<_Track> _tracks = const [];

  /// Playlist index the state currently reflects.
  int? _index;
  int _loadToken = 0;
  bool _loading = false;

  /// Playlist index of a seek in flight, to tell it from the player moving
  /// on by itself.
  int? _seekTarget;

  @override
  PlaybackState build() {
    final store = ref.read(localStoreProvider);
    _player = AudioPlayer();
    final subs = <StreamSubscription<void>>[
      _player.currentIndexStream.listen(_onIndex),
      _player.playerStateStream.listen(_onPlayerState),
      _player.errorStream.listen((_) => state = state.copyWith(error: _audioError)),
    ];
    ref.listen(reciterProvider, (_, _) => unawaited(_changeReciter()));
    mediaButtons
      ..onNext = (() => unawaited(pressNext()))
      ..onPrevious = (() => unawaited(pressPrevious()));
    ref.onDispose(() {
      mediaButtons
        ..onNext = null
        ..onPrevious = null;
      for (final s in subs) {
        s.cancel();
      }
      _player.dispose();
    });
    final lastSurah = store.lastSurah;
    return PlaybackState(
      speed: store.speed,
      translationOn: store.translationOn,
      blockTranslation: store.blockTranslation,
      repeatCount: store.repeatCount,
      blockRepeat: store.blockRepeat,
      last: lastSurah == null ? null : (surah: lastSurah, verse: store.lastVerse),
    );
  }

  static const _audioError = 'Could not load the audio. Check your connection and try again.';

  /// Plays [surah] from [verseIndex], loading it first unless it is already
  /// the surah in the player.
  Future<void> start(SurahInfo surah, List<Verse> verses, int verseIndex) async {
    if (state.surah?.number == surah.number && state.error == null && !_loading) {
      await jumpTo(verseIndex);
    } else {
      state = state.copyWith(
        surah: surah,
        verses: verses,
        verseIndex: verseIndex,
        inTranslation: false,
        clearRange: true,
      );
      if (!await _load(verseIndex)) return;
    }
    unawaited(_player.play());
  }

  void togglePlay() => _player.playing ? _player.pause() : unawaited(_player.play());

  Future<void> pause() => _player.pause();

  void resume() => unawaited(_player.play());

  Future<void> jumpTo(int verseIndex) async {
    if (_loading || verseIndex < 0 || verseIndex >= state.verses.length) return;
    if (state.range != null && !state.inRange(verseIndex)) {
      // Choosing a verse outside the block ends memorizing it.
      state = state.copyWith(clearRange: true);
      await _reload(verseIndex);
      return;
    }
    final i = _tracks.indexWhere((t) => t.verse == verseIndex);
    if (i < 0) {
      await _reload(verseIndex); // Outside the window in the playlist.
    } else {
      await _seekTo(i);
    }
  }

  /// Memorizes verses [start] to [end] (indexes) of [surah]: each verse's
  /// Arabic is recited [perVerse] times, and the block is played [rounds]
  /// times (0 for without end), then playback moves on, or stops if
  /// [stopAtEnd].
  Future<void> memorize(
    SurahInfo surah,
    List<Verse> verses,
    int start,
    int end, {
    required int perVerse,
    required int rounds,
    required bool translation,
    bool stopAtEnd = false,
  }) async {
    ref.read(localStoreProvider)
      ..repeatCount = perVerse
      ..blockRepeat = rounds
      ..blockTranslation = translation;
    ref.read(myMemorizationProvider.notifier).touch(surah.number);
    state = state.copyWith(
      surah: surah,
      verses: verses,
      verseIndex: start,
      inTranslation: false,
      range: (start: start, end: end),
      memorizing: true,
      stopAtEnd: stopAtEnd,
      repeatCount: perVerse,
      blockRepeat: rounds,
      blockTranslation: translation,
      round: 1,
    );
    if (await _load(start)) unawaited(_player.play());
  }

  /// Plays verses [start] to [end] (indexes) of [surah] once, from [from],
  /// with the usual repeat and translation settings, then stops: a passage
  /// on its own, such as Ayat al-Kursi.
  Future<void> playPassage(SurahInfo surah, List<Verse> verses, int start, int end, {int? from}) async {
    final at = (from ?? start).clamp(start, end);
    state = state.copyWith(
      surah: surah,
      verses: verses,
      verseIndex: at,
      inTranslation: false,
      range: (start: start, end: end),
      memorizing: false,
      stopAtEnd: true,
      round: 1,
    );
    if (await _load(at)) unawaited(_player.play());
  }

  /// Stops looping the block and returns to the whole surah, in place.
  Future<void> stopMemorizing() async {
    if (state.range == null) return;
    state = state.copyWith(clearRange: true);
    await _reload(state.verseIndex);
  }

  Future<void> _seekTo(int index) {
    // Restarting the current track brings no index change to wait for.
    _seekTarget = index == _index ? null : index;
    return _player.seek(Duration.zero, index: index);
  }

  /// The last verse next() can reach: the end of the block, if memorizing.
  int get lastReachable => state.range?.end ?? state.verses.length - 1;

  Future<void> next() async {
    if (state.verseIndex < lastReachable) await jumpTo(state.verseIndex + 1);
  }

  /// Goes back to the start of the current verse, or to the previous verse
  /// when already at the start. Stays within the block being memorized.
  Future<void> previous() {
    final first = _tracks.indexWhere((t) => t.verse == state.verseIndex);
    final atStart = _index == first && _player.position < const Duration(seconds: 3);
    final firstVerse = state.range?.start ?? 0;
    return jumpTo(atStart && state.verseIndex > firstVerse ? state.verseIndex - 1 : state.verseIndex);
  }

  final _presses = PressCounter();
  bool _changingSurah = false;

  /// Presses of the same button in a row that change the surah.
  static const _surahPresses = 3;

  /// The next button of headphones or the lock screen: the next verse, and
  /// from the last verse the next surah; the third quick press goes to the
  /// next surah from anywhere. A block or passage is not left by accident:
  /// inside one it only moves between its verses.
  Future<void> pressNext() async {
    if (state.surah == null) return;
    final surah = _presses.press('next', DateTime.now()) >= _surahPresses;
    if (state.range == null && (surah || state.verseIndex >= lastReachable)) return _changeSurah(1);
    await next();
  }

  /// The previous button: the start of the verse, or the verse before when
  /// already there; the third quick press goes to the previous surah.
  Future<void> pressPrevious() async {
    if (state.surah == null) return;
    final surah = _presses.press('previous', DateTime.now()) >= _surahPresses;
    if (state.range == null && surah) return _changeSurah(-1);
    await previous();
  }

  /// Moves to the start of the surah [by] places away, playing on if it was
  /// playing. Stays where it is if there is none, or it cannot be fetched.
  Future<void> _changeSurah(int by) async {
    final from = state.surah;
    if (from == null || _changingSurah) return;
    _changingSurah = true;
    _presses.reset();
    try {
      const wait = Duration(seconds: 15);
      final surahs = await ref.read(surahsProvider.future).timeout(wait);
      final to = surahs.where((s) => s.number == from.number + by).firstOrNull;
      if (to == null) return;
      final verses = await ref.read(versesProvider(to.number).future).timeout(wait);
      // Something else was chosen in the meantime.
      if (state.surah?.number != from.number || state.range != null) return;
      final wasPlaying = _player.playing;
      state = state.copyWith(surah: to, verses: verses, verseIndex: 0, inTranslation: false, clearRange: true);
      if (await _load(0) && wasPlaying) unawaited(_player.play());
    } on Exception {
      // Offline and not on the device: carry on with this surah.
    } finally {
      _changingSurah = false;
    }
  }

  Future<void> setSpeed(double speed) async {
    ref.read(localStoreProvider).speed = speed;
    state = state.copyWith(speed: speed);
    await _player.setSpeed(speed);
  }

  /// Sets how many times each verse's Arabic is recited: 1 for no repeat,
  /// 0 for without end. The playlist changes shape, so it is rebuilt from
  /// the current verse.
  Future<void> setRepeat(int count) async {
    ref.read(localStoreProvider).repeatCount = count;
    state = state.copyWith(repeatCount: count);
    if (state.surah != null) await _reload(state.verseIndex);
  }

  /// Turns the translation voice on or off: for the block, while
  /// memorizing one, else for the whole surah.
  Future<void> toggleTranslation() async {
    final on = !state.speaksTranslation;
    final store = ref.read(localStoreProvider);
    if (state.memorizing) {
      store.blockTranslation = on;
      state = state.copyWith(blockTranslation: on, inTranslation: false);
    } else {
      store.translationOn = on;
      state = state.copyWith(translationOn: on, inTranslation: false);
    }
    if (state.surah != null) await _reload(state.verseIndex);
  }

  /// Reloads the surah in the player with the newly chosen reciter, keeping
  /// its place and whether it was playing.
  Future<void> _changeReciter() async {
    final surah = state.surah;
    if (surah == null) return;
    final token = ++_loadToken;
    _loading = true;
    state = state.copyWith(buffering: true, clearError: true);
    final List<Verse> verses;
    try {
      verses = await ref.read(versesProvider(surah.number).future);
    } on Exception catch (e) {
      if (token != _loadToken) return;
      _loading = false;
      state = state.copyWith(buffering: false, playing: false, error: '$e');
      return;
    }
    if (token != _loadToken || state.surah?.number != surah.number) return;
    state = state.copyWith(verses: verses, inTranslation: false);
    await _reload(state.verseIndex);
  }

  /// Rebuilds the playlist at [verseIndex], playing on if it was playing.
  Future<void> _reload(int verseIndex) async {
    final wasPlaying = _player.playing;
    if (await _load(verseIndex) && wasPlaying) unawaited(_player.play());
  }

  /// Whether the playlist holds the whole block being memorized.
  bool get _wholeBlock {
    final range = state.range;
    return range != null && _tracks.isNotEmpty && _tracks.first.verse == range.start && _tracks.last.verse == range.end;
  }

  bool get _roundsLeft => state.memorizing && (state.blockRepeat == 0 || state.round < state.blockRepeat);

  /// Loops the current track when it is Arabic repeated without end, else
  /// loops the whole block while it has rounds left.
  Future<void> _applyLoopMode() {
    final i = _index;
    final LoopMode mode;
    if (state.repeatCount == 0 && i != null && i < _tracks.length && !_tracks[i].translation) {
      mode = LoopMode.one;
    } else if (_wholeBlock && _roundsLeft) {
      mode = LoopMode.all;
    } else {
      mode = LoopMode.off;
    }
    return _player.setLoopMode(mode);
  }

  /// The tracks of verses [from] onwards, up to [last] or until the playlist
  /// is full.
  List<_Track> _window(int from, int last) {
    final recitations = state.repeatCount < 1 ? 1 : state.repeatCount;
    final tracks = <_Track>[];
    for (var v = from; v <= last; v++) {
      final perVerse = recitations + (state.speaksTranslation ? 1 : 0);
      if (tracks.isNotEmpty && tracks.length + perVerse > _maxTracks) break;
      tracks.addAll([
        for (var r = 1; r <= recitations; r++) (verse: v, translation: false, recitation: r),
        if (state.speaksTranslation) (verse: v, translation: true, recitation: recitations),
      ]);
    }
    return tracks;
  }

  /// Builds the playlist from [verseIndex] and positions it there. Returns
  /// false if it failed or was overtaken by a newer load.
  Future<bool> _load(int verseIndex) async {
    final surah = state.surah!;
    final token = ++_loadToken;
    _loading = true;
    _index = null;
    _seekTarget = null;
    state = state.copyWith(buffering: true, clearError: true);

    final range = state.range;
    if (range != null) verseIndex = verseIndex.clamp(range.start, range.end);
    final tracks = _window(verseIndex, lastReachable);
    final reciter = ref.read(reciterProvider).name;
    final translator = '${Config.translationLanguage} · ${Config.translationVoiceName}';
    final cache = ref.read(audioCacheProvider);
    final sources = [
      for (final t in tracks)
        CachedAudioSource(
          t.translation ? state.verses[t.verse].translationAudio : state.verses[t.verse].arabicAudio,
          cache,
          tag: _tag(surah, state.verses[t.verse], t, t.translation ? translator : reciter),
        ),
    ];

    try {
      await _player.setAudioSources(sources, initialIndex: 0, initialPosition: Duration.zero);
      await _player.setSpeed(state.speed);
    } on PlayerInterruptedException {
      return false; // A newer load took over and owns the state now.
    } on Exception {
      if (token != _loadToken) return false;
      _loading = false;
      state = state.copyWith(buffering: false, playing: false, error: _audioError);
      return false;
    }
    if (token != _loadToken) return false;
    _tracks = tracks;
    _loading = false;
    _applyIndex(_player.currentIndex ?? 0);
    return true;
  }

  MediaItem _tag(SurahInfo surah, Verse v, _Track t, String by) => MediaItem(
    // Unique per track: the same verse may be in the playlist many times.
    id: '${surah.number}:${v.number}:${t.translation ? 'tr' : 'ar${t.recitation}'}',
    title: v.isBismillah ? '${surah.englishName} · Bismillah' : '${surah.englishName} ${surah.number}:${v.number}',
    artist: by,
    album: surah.englishName,
  );

  void _onIndex(int? index) {
    // While a playlist is being swapped, indexes may belong to the old one.
    // The stream also repeats the current index on every player event.
    if (index == null || _loading || index == _index) return;
    final sought = index == _seekTarget;
    if (sought) _seekTarget = null;
    if (!sought && index == 0 && _index == _tracks.length - 1 && _wholeBlock) {
      // The block wrapped around to its start by itself: a new round.
      state = state.copyWith(round: state.round + 1);
    }
    _applyIndex(index);
  }

  void _applyIndex(int index) {
    final surah = state.surah;
    if (surah == null || index >= _tracks.length) return;
    _index = index;
    final t = _tracks[index];
    final last = (surah: surah.number, verse: state.verses[t.verse].number);
    if (last != state.last) ref.read(localStoreProvider).saveLast(last.surah, last.verse);
    state = state.copyWith(verseIndex: t.verse, inTranslation: t.translation, recitation: t.recitation, last: last);
    unawaited(_applyLoopMode());
    _prefetchAhead();
  }

  /// Downloads the audio of the verse playing and the next few, in the order
  /// they will play, so they play from the device without waiting on the
  /// network.
  void _prefetchAhead() {
    final i = _index;
    if (i == null || _tracks.isEmpty) return;
    final verses = <int>[];
    void add(int v) {
      if (verses.length <= Config.prefetchVerses && !verses.contains(v)) verses.add(v);
    }

    // The playlist from here on, wrapping round when a block loops; then
    // the verses after it.
    for (final t in _tracks.skip(i)) {
      add(t.verse);
    }
    if (_wholeBlock && _roundsLeft) {
      for (final t in _tracks.take(i)) {
        add(t.verse);
      }
    }
    for (var v = _tracks.last.verse + 1; v <= lastReachable && verses.length <= Config.prefetchVerses; v++) {
      add(v);
    }
    ref.read(audioCacheProvider).prefetch([
      for (final v in verses) ...[
        state.verses[v].arabicAudio,
        if (state.speaksTranslation) state.verses[v].translationAudio,
      ],
    ]);
  }

  void _onPlayerState(PlayerState ps) {
    final completed = ps.processingState == ProcessingState.completed;
    state = state.copyWith(
      playing: ps.playing && !completed,
      buffering: ps.processingState == ProcessingState.loading || ps.processingState == ProcessingState.buffering,
    );
    if (completed && !_loading) unawaited(_onCompleted());
  }

  /// The playlist has played to its end: load the next window, start the
  /// block's next round, move on past the block, or stop at the surah's end.
  Future<void> _onCompleted() async {
    if (_tracks.isEmpty) return;
    final after = _tracks.last.verse + 1;
    final range = state.range;

    if (after <= lastReachable) {
      if (await _load(after)) unawaited(_player.play());
      return;
    }
    if (range != null) {
      if (_roundsLeft) {
        // Only a block bigger than the playlist gets here: a whole block
        // loops instead. Start the next round from its first window.
        state = state.copyWith(round: state.round + 1);
        if (await _load(range.start)) unawaited(_player.play());
        return;
      }
      // Every round played (or the passage played once): stop, or on to the
      // verse after the block.
      final stop = state.stopAtEnd;
      state = state.copyWith(
        clearRange: true,
        finished: state.memorizing
            ? (
                surah: state.surah!.number,
                firstVerse: state.verses[range.start].number,
                lastVerse: state.verses[range.end].number,
                at: DateTime.now(),
              )
            : null,
      );
      if (stop) {
        await _player.pause();
        await _load(range.start);
        return;
      }
      if (after < state.verses.length) {
        if (await _load(after)) unawaited(_player.play());
        return;
      }
    }
    // The end of the surah.
    await _player.pause();
    await _load(0);
  }
}
