import 'package:audio_service_platform_interface/audio_service_platform_interface.dart';

/// What the next and previous buttons do, on headphones, the lock screen and
/// the notification. The player sets these; until then they do nothing
/// special.
class MediaButtons {
  void Function()? onNext;
  void Function()? onPrevious;
}

final mediaButtons = MediaButtons();

/// Sends the next and previous buttons to [mediaButtons]. Left to itself
/// just_audio_background moves one recording at a time: from a verse's
/// Arabic to its translation, or to its next repeat. Call it before
/// JustAudioBackground.init, which picks the platform up.
void installMediaButtons() =>
    AudioServicePlatform.instance = ButtonsPlatform(AudioServicePlatform.instance, mediaButtons);

/// Counts quick presses of the same button: 1, 2, 3 and so on.
class PressCounter {
  /// Longest time from one press to the next for both to count together. A
  /// headphone button set to "double click" takes a while to press again.
  static const gap = Duration(milliseconds: 1200);

  Object? _button;
  DateTime? _at;
  var _count = 0;

  int press(Object button, DateTime now) {
    final at = _at;
    final quick = button == _button && at != null && now.difference(at) <= gap;
    _button = button;
    _at = now;
    return _count = quick ? _count + 1 : 1;
  }

  void reset() => _at = null;
}

/// Passes everything on to the real platform but the next and previous
/// buttons, which it keeps available and hands to [MediaButtons].
class ButtonsPlatform extends AudioServicePlatform {
  ButtonsPlatform(this._to, this._buttons);
  final AudioServicePlatform _to;
  final MediaButtons _buttons;

  static const _previous = MediaControlMessage(
    androidIcon: 'drawable/audio_service_skip_previous',
    label: 'Previous verse',
    action: MediaActionMessage.skipToPrevious,
  );
  static const _next = MediaControlMessage(
    androidIcon: 'drawable/audio_service_skip_next',
    label: 'Next verse',
    action: MediaActionMessage.skipToNext,
  );

  @override
  void setHandlerCallbacks(AudioHandlerCallbacks callbacks) => _to.setHandlerCallbacks(_Callbacks(callbacks, _buttons));

  /// Offers both buttons always: the package leaves next out on the last
  /// recording, where it is needed to go on to the next surah.
  @override
  Future<void> setState(SetStateRequest request) {
    final s = request.state;
    if (s.controls.isEmpty) return _to.setState(request);
    final others = [
      for (final c in s.controls)
        if (c.action != MediaActionMessage.skipToNext && c.action != MediaActionMessage.skipToPrevious) c,
    ];
    final controls = [_previous, ...others, _next];
    return _to.setState(
      SetStateRequest(
        state: PlaybackStateMessage(
          processingState: s.processingState,
          playing: s.playing,
          controls: controls,
          androidCompactActionIndices: [
            for (final (i, c) in controls.indexed)
              if (c.action != MediaActionMessage.stop) i,
          ],
          systemActions: s.systemActions,
          updatePosition: s.updatePosition,
          bufferedPosition: s.bufferedPosition,
          speed: s.speed,
          updateTime: s.updateTime,
          errorCode: s.errorCode,
          errorMessage: s.errorMessage,
          repeatMode: s.repeatMode,
          shuffleMode: s.shuffleMode,
          captioningEnabled: s.captioningEnabled,
          queueIndex: s.queueIndex,
        ),
      ),
    );
  }

  @override
  Future<void> configure(ConfigureRequest request) => _to.configure(request);
  @override
  Future<void> setQueue(SetQueueRequest request) => _to.setQueue(request);
  @override
  Future<void> setMediaItem(SetMediaItemRequest request) => _to.setMediaItem(request);
  @override
  Future<void> stopService(StopServiceRequest request) => _to.stopService(request);
  @override
  Future<void> setAndroidPlaybackInfo(SetAndroidPlaybackInfoRequest request) => _to.setAndroidPlaybackInfo(request);
  @override
  Future<void> androidForceEnableMediaButtons(AndroidForceEnableMediaButtonsRequest request) =>
      _to.androidForceEnableMediaButtons(request);
  @override
  Future<void> notifyChildrenChanged(NotifyChildrenChangedRequest request) => _to.notifyChildrenChanged(request);
}

class _Callbacks extends AudioHandlerCallbacks {
  _Callbacks(this._to, this._buttons);
  final AudioHandlerCallbacks _to;
  final MediaButtons _buttons;

  /// Headphone buttons come here on Android; the lock screen's come to the
  /// two below, as do all of them on iOS.
  @override
  Future<void> click(ClickRequest request) => switch (request.button) {
    MediaButtonMessage.next => skipToNext(const SkipToNextRequest()),
    MediaButtonMessage.previous => skipToPrevious(const SkipToPreviousRequest()),
    MediaButtonMessage.media => _to.click(request),
  };

  @override
  Future<void> skipToNext(SkipToNextRequest request) async {
    final next = _buttons.onNext;
    next == null ? await _to.skipToNext(request) : next();
  }

  @override
  Future<void> skipToPrevious(SkipToPreviousRequest request) async {
    final previous = _buttons.onPrevious;
    previous == null ? await _to.skipToPrevious(request) : previous();
  }

  @override
  Future<void> prepare(PrepareRequest request) => _to.prepare(request);
  @override
  Future<void> prepareFromMediaId(PrepareFromMediaIdRequest request) => _to.prepareFromMediaId(request);
  @override
  Future<void> prepareFromSearch(PrepareFromSearchRequest request) => _to.prepareFromSearch(request);
  @override
  Future<void> prepareFromUri(PrepareFromUriRequest request) => _to.prepareFromUri(request);
  @override
  Future<void> play(PlayRequest request) => _to.play(request);
  @override
  Future<void> playFromMediaId(PlayFromMediaIdRequest request) => _to.playFromMediaId(request);
  @override
  Future<void> playFromSearch(PlayFromSearchRequest request) => _to.playFromSearch(request);
  @override
  Future<void> playFromUri(PlayFromUriRequest request) => _to.playFromUri(request);
  @override
  Future<void> playMediaItem(PlayMediaItemRequest request) => _to.playMediaItem(request);
  @override
  Future<void> pause(PauseRequest request) => _to.pause(request);
  @override
  Future<void> stop(StopRequest request) => _to.stop(request);
  @override
  Future<void> addQueueItem(AddQueueItemRequest request) => _to.addQueueItem(request);
  @override
  Future<void> insertQueueItem(InsertQueueItemRequest request) => _to.insertQueueItem(request);
  @override
  Future<void> removeQueueItem(RemoveQueueItemRequest request) => _to.removeQueueItem(request);
  @override
  Future<void> removeQueueItemAt(RemoveQueueItemAtRequest request) => _to.removeQueueItemAt(request);
  @override
  Future<void> fastForward(FastForwardRequest request) => _to.fastForward(request);
  @override
  Future<void> rewind(RewindRequest request) => _to.rewind(request);
  @override
  Future<void> skipToQueueItem(SkipToQueueItemRequest request) => _to.skipToQueueItem(request);
  @override
  Future<void> seek(SeekRequest request) => _to.seek(request);
  @override
  Future<void> setRating(SetRatingRequest request) => _to.setRating(request);
  @override
  Future<void> setCaptioningEnabled(SetCaptioningEnabledRequest request) => _to.setCaptioningEnabled(request);
  @override
  Future<void> setRepeatMode(SetRepeatModeRequest request) => _to.setRepeatMode(request);
  @override
  Future<void> setShuffleMode(SetShuffleModeRequest request) => _to.setShuffleMode(request);
  @override
  Future<void> seekBackward(SeekBackwardRequest request) => _to.seekBackward(request);
  @override
  Future<void> seekForward(SeekForwardRequest request) => _to.seekForward(request);
  @override
  Future<void> setSpeed(SetSpeedRequest request) => _to.setSpeed(request);
  @override
  Future<dynamic> customAction(CustomActionRequest request) => _to.customAction(request);
  @override
  Future<void> onTaskRemoved(OnTaskRemovedRequest request) => _to.onTaskRemoved(request);
  @override
  Future<void> onNotificationDeleted(OnNotificationDeletedRequest request) => _to.onNotificationDeleted(request);
  @override
  Future<void> onNotificationClicked(OnNotificationClickedRequest request) => _to.onNotificationClicked(request);
  @override
  Future<GetChildrenResponse> getChildren(GetChildrenRequest request) => _to.getChildren(request);
  @override
  Future<GetMediaItemResponse> getMediaItem(GetMediaItemRequest request) => _to.getMediaItem(request);
  @override
  Future<SearchResponse> search(SearchRequest request) => _to.search(request);
  @override
  Future<void> androidSetRemoteVolume(AndroidSetRemoteVolumeRequest request) => _to.androidSetRemoteVolume(request);
  @override
  Future<void> androidAdjustRemoteVolume(AndroidAdjustRemoteVolumeRequest request) =>
      _to.androidAdjustRemoteVolume(request);
}
