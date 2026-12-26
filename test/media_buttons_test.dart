import 'package:audio_service_platform_interface/audio_service_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quran_app/player/media_buttons.dart';

class _Platform extends AudioServicePlatform {
  AudioHandlerCallbacks? callbacks;
  PlaybackStateMessage? state;

  @override
  void setHandlerCallbacks(AudioHandlerCallbacks callbacks) => this.callbacks = callbacks;

  @override
  Future<void> setState(SetStateRequest request) async => state = request.state;
}

class _Handler implements AudioHandlerCallbacks {
  final calls = <String>[];

  @override
  dynamic noSuchMethod(Invocation i) {
    calls.add('${i.memberName}'.split('"')[1]);
    return Future<void>.value();
  }
}

void main() {
  test('headphone and lock-screen buttons reach the player, the rest passes through', () async {
    final platform = _Platform(), handler = _Handler(), pressed = <String>[];
    ButtonsPlatform(
      platform,
      MediaButtons()
        ..onNext = (() => pressed.add('next'))
        ..onPrevious = (() => pressed.add('previous')),
    ).setHandlerCallbacks(handler);
    final c = platform.callbacks!;
    await c.click(const ClickRequest(button: MediaButtonMessage.next));
    await c.click(const ClickRequest(button: MediaButtonMessage.previous));
    await c.skipToNext(const SkipToNextRequest());
    await c.skipToPrevious(const SkipToPreviousRequest());
    await c.click(const ClickRequest(button: MediaButtonMessage.media));
    await c.pause(const PauseRequest());
    expect(pressed, ['next', 'previous', 'next', 'previous']);
    expect(handler.calls, ['click', 'pause']);
  });

  test('next and previous stay available on the last recording', () async {
    final platform = _Platform();
    const pause = MediaControlMessage(androidIcon: 'p', label: 'Pause', action: MediaActionMessage.pause);
    const stop = MediaControlMessage(androidIcon: 's', label: 'Stop', action: MediaActionMessage.stop);
    await ButtonsPlatform(
      platform,
      MediaButtons(),
    ).setState(SetStateRequest(state: PlaybackStateMessage(playing: true, controls: const [pause, stop])));
    expect(platform.state!.controls.map((c) => c.action), [
      MediaActionMessage.skipToPrevious,
      MediaActionMessage.pause,
      MediaActionMessage.stop,
      MediaActionMessage.skipToNext,
    ]);
    expect(platform.state!.androidCompactActionIndices, [0, 1, 3]);
    expect(platform.state!.playing, isTrue);
  });

  test('counts quick presses of the same button', () {
    final p = PressCounter();
    var t = DateTime(2026);
    int press(String b, int ms) => p.press(b, t = t.add(Duration(milliseconds: ms)));
    expect(press('next', 0), 1);
    expect(press('next', 800), 2);
    expect(press('next', 800), 3);
    expect(press('previous', 300), 1);
    expect(press('previous', 2000), 1);
  });
}
