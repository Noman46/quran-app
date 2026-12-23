import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:record/record.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/providers.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../player/playback_controller.dart';
import 'recordings.dart';
import 'tajweed_check.dart';

/// Opens the practice sheet for one verse: listen to the reciter, record
/// yourself, and compare the two. The surah being played pauses meanwhile.
Future<void> showPracticeSheet(BuildContext context, WidgetRef ref, SurahInfo surah, Verse verse) {
  unawaited(ref.read(playbackProvider.notifier).pause());
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => _PracticeSheet(surah, verse),
  );
}

/// What the sheet is playing: the reciter, your recording, or one then the
/// other.
enum _Playing { reciter, you, both }

class _PracticeSheet extends ConsumerStatefulWidget {
  const _PracticeSheet(this.surah, this.verse);
  final SurahInfo surah;
  final Verse verse;

  @override
  ConsumerState<_PracticeSheet> createState() => _PracticeSheetState();
}

class _PracticeSheetState extends ConsumerState<_PracticeSheet> {
  // The surah player is the app's one background player, so the sheet has
  // its own, plain player.
  final _player = AudioPlayer();
  final _recorder = AudioRecorder();
  late final StreamSubscription<void> _completeSub;

  _Playing? _playing;

  /// For "both": your recording is still to come after the reciter.
  bool _youNext = false;

  bool _recording = false;
  Duration _elapsed = Duration.zero;
  Timer? _timer;

  /// Microphone level while recording, 0 to 1.
  double _level = 0;
  StreamSubscription<Amplitude>? _levelSub;

  String? _message;

  /// The tajweed check of the current recording, while running and after.
  bool _checking = false;

  /// The check is taking long: the online checker is probably waking up (a
  /// normal check takes 5–10 seconds on its free server).
  bool _slowCheck = false;
  Timer? _slowTimer;
  TajweedResult? _result;
  String? _checkError;

  int get _s => widget.surah.number;
  int get _v => widget.verse.number;
  RecordingsController get _recordings => ref.read(recordingsProvider.notifier);

  @override
  void initState() {
    super.initState();
    _completeSub = _player.onPlayerComplete.listen((_) => _onTrackDone());
  }

  @override
  void dispose() {
    _completeSub.cancel();
    _timer?.cancel();
    _slowTimer?.cancel();
    _levelSub?.cancel();
    if (_recording) {
      // Closed mid-recording: throw the draft away.
      unawaited(
        _recorder.stop().then((path) {
          if (path != null) File(path).delete().ignore();
        }),
      );
    }
    _recorder.dispose();
    _player.dispose();
    super.dispose();
  }

  Future<void> _onTrackDone() async {
    if (_youNext) {
      _youNext = false;
      await _player.play(DeviceFileSource(await _recordings.pathFor(_s, _v)));
      return;
    }
    if (mounted) setState(() => _playing = null);
  }

  Future<void> _play(_Playing what) async {
    if (_recording) return;
    await _player.stop();
    if (_playing == what) {
      // Tapping what is playing stops it.
      setState(() => _playing = null);
      return;
    }
    setState(() {
      _playing = what;
      _message = null;
    });
    _youNext = what == _Playing.both;
    try {
      if (what == _Playing.you) {
        await _player.play(DeviceFileSource(await _recordings.pathFor(_s, _v)));
      } else {
        await _player.play(UrlSource(widget.verse.arabicAudio));
      }
    } on Exception {
      setState(() {
        _playing = null;
        _message = 'Could not play the audio. Check your connection and try again.';
      });
    }
  }

  Future<void> _toggleRecording() async {
    if (_recording) {
      await _stopRecording();
    } else {
      await _startRecording();
    }
  }

  Future<void> _startRecording() async {
    await _player.stop();
    setState(() {
      _playing = null;
      _message = null;
    });
    if (!await _recorder.hasPermission()) {
      setState(() => _message = 'Microphone access is off. Allow it for Quran in your phone\'s Settings.');
      return;
    }
    final draft = await _recordings.draftPathFor(_s, _v);
    try {
      await _recorder.start(const RecordConfig(encoder: AudioEncoder.aacLc, numChannels: 1), path: draft);
    } on Exception {
      setState(() => _message = 'Could not start recording.');
      return;
    }
    final started = DateTime.now();
    _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      setState(() => _elapsed = DateTime.now().difference(started));
    });
    _levelSub = _recorder.onAmplitudeChanged(const Duration(milliseconds: 100)).listen((a) {
      // dBFS: about -50 is quiet, 0 is as loud as it goes.
      setState(() => _level = ((a.current + 50) / 50).clamp(0.0, 1.0));
    });
    setState(() {
      _recording = true;
      _elapsed = Duration.zero;
    });
  }

  Future<void> _stopRecording() async {
    _timer?.cancel();
    await _levelSub?.cancel();
    await _recorder.stop();
    setState(() {
      _recording = false;
      _level = 0;
    });
    await _recordings.keep(_s, _v);
    // A new recording: the last check was of the old one.
    setState(() {
      _result = null;
      _checkError = null;
    });
  }

  Future<void> _check() async {
    await _player.stop();
    setState(() {
      _playing = null;
      _checking = true;
      _slowCheck = false;
      _result = null;
      _checkError = null;
    });
    _slowTimer = Timer(const Duration(seconds: 15), () {
      if (mounted) setState(() => _slowCheck = true);
    });
    try {
      final result = await checkTajweed(
        server: ref.read(tajweedServerProvider),
        recording: await _recordings.pathFor(_s, _v),
        surah: _s,
        verse: _v,
      );
      if (mounted) setState(() => _result = result);
    } on TajweedCheckException catch (e) {
      if (mounted) setState(() => _checkError = e.message);
    } finally {
      _slowTimer?.cancel();
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _editServer() async {
    final controller = TextEditingController(text: ref.read(tajweedServerProvider));
    final address = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Tajweed checker'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'The address of the computer running the checker, e.g. 192.168.1.20:8765. Leave empty for the default.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(border: OutlineInputBorder(), hintText: 'http://192.168.1.20:8765'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, controller.text), child: const Text('Save')),
        ],
      ),
    );
    if (address != null) {
      ref.read(tajweedServerProvider.notifier).set(address);
      setState(() => _checkError = null);
    }
  }

  Future<void> _share(BuildContext buttonContext) async {
    final box = buttonContext.findRenderObject() as RenderBox?;
    final name = '${widget.surah.englishName} ${widget.verse.isBismillah ? 'Bismillah' : '$_s:$_v'}';
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(await _recordings.pathFor(_s, _v), mimeType: 'audio/mp4')],
        text: 'My recitation of $name',
        subject: 'My recitation of $name',
        sharePositionOrigin: box == null ? null : box.localToGlobal(Offset.zero) & box.size,
      ),
    );
  }

  Future<void> _delete() async {
    await _player.stop();
    setState(() {
      _playing = null;
      _result = null;
      _checkError = null;
    });
    await _recordings.delete(_s, _v);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasRecording = ref.watch(recordingsProvider).value?.contains(recordingKey(_s, _v)) ?? false;
    final reciter = ref.watch(reciterProvider).name;
    final title = widget.verse.isBismillah ? 'Bismillah' : 'Verse $_v';

    Widget playButton(_Playing what, String label, IconData icon, {bool enabled = true}) {
      final on = _playing == what;
      return Expanded(
        child: OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
            foregroundColor: on ? scheme.primary : null,
            side: on ? BorderSide(color: scheme.primary, width: 1.5) : null,
          ),
          icon: Icon(on ? Icons.stop : icon),
          label: Text(label),
          onPressed: enabled && !_recording ? () => _play(what) : null,
        ),
      );
    }

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Practise ${widget.surah.englishName} · $title', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text('Listen to $reciter, record yourself, then compare.', style: theme.textTheme.bodySmall),
            const SizedBox(height: 16),
            Text(
              widget.verse.arabic,
              textDirection: TextDirection.rtl,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: Fonts.arabic,
                fontSize: 24,
                height: 2,
                letterSpacing: 0,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 20),
            Center(
              child: Column(
                children: [
                  SizedBox.square(
                    dimension: 84,
                    child: IconButton.filled(
                      tooltip: _recording ? 'Stop recording' : (hasRecording ? 'Record again' : 'Record yourself'),
                      iconSize: 40,
                      style: IconButton.styleFrom(backgroundColor: _recording ? scheme.error : scheme.primary),
                      icon: Icon(_recording ? Icons.stop : Icons.mic),
                      onPressed: _toggleRecording,
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (_recording) ...[
                    Text(
                      'Recording  ${_clock(_elapsed)}',
                      style: theme.textTheme.labelLarge?.copyWith(color: scheme.error),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: 180,
                      child: LinearProgressIndicator(
                        value: _level,
                        minHeight: 6,
                        borderRadius: BorderRadius.circular(3),
                        color: scheme.error,
                        backgroundColor: scheme.outline,
                      ),
                    ),
                  ] else
                    Text(
                      hasRecording ? 'Tap to record again' : 'Tap to record yourself',
                      style: theme.textTheme.labelLarge,
                    ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                playButton(_Playing.reciter, 'Reciter', Icons.record_voice_over_outlined),
                const SizedBox(width: 8),
                playButton(_Playing.you, 'You', Icons.person_outline, enabled: hasRecording),
                const SizedBox(width: 8),
                playButton(_Playing.both, 'Both', Icons.compare_arrows, enabled: hasRecording),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Both plays the reciter, then you, one after the other.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
            if (_message != null) ...[
              const SizedBox(height: 12),
              Text(
                _message!,
                textAlign: TextAlign.center,
                style: TextStyle(color: scheme.error),
              ),
            ],
            if (hasRecording && !_recording) ...[
              const SizedBox(height: 20),
              FilledButton.tonalIcon(
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                icon: _checking
                    ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.fact_check_outlined),
                label: Text(_checking ? 'Checking…' : (_result == null ? 'Check my tajweed' : 'Check again')),
                onPressed: _checking ? null : _check,
              ),
              if (_checking && _slowCheck) ...[
                const SizedBox(height: 10),
                Text(
                  'Waking up the checker… The first check after a while can take up to a minute.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
              if (_checkError != null) ...[
                const SizedBox(height: 10),
                Text(
                  _checkError!,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: scheme.error),
                ),
                TextButton(onPressed: _editServer, child: const Text('Change the checker address')),
              ],
              if (_result != null) ...[
                const SizedBox(height: 16),
                _TajweedResultView(_result!, onEditServer: _editServer),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Builder(
                      builder: (buttonContext) => TextButton.icon(
                        icon: const Icon(Icons.share_outlined),
                        label: const Text('Send to my teacher'),
                        onPressed: () => _share(buttonContext),
                      ),
                    ),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: scheme.error),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Delete'),
                    onPressed: _delete,
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _clock(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
}

/// The tajweed check of a recording: each word of the verse, marked, and the
/// remarks about the words that have any.
class _TajweedResultView extends StatelessWidget {
  const _TajweedResultView(this.result, {required this.onEditServer});
  final TajweedResult result;
  final VoidCallback onEditServer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const good = Color(0xFF2E7D32);
    const subtle = Color(0xFFB26A00);

    Color colorOf(TajweedWord w) => w.ok ? good : (w.clearMistake ? scheme.error : subtle);

    if (result.silent) {
      return Text(
        'No recitation was heard in the recording. Record again, closer to the phone.',
        textAlign: TextAlign.center,
        style: TextStyle(color: scheme.error),
      );
    }
    final remarked = result.remarked;
    final words = result.words;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            remarked == 0 ? 'Every word sounds right' : 'Remarks on $remarked of ${words.length} words',
            style: theme.textTheme.titleMedium?.copyWith(color: remarked == 0 ? good : null),
          ),
          const SizedBox(height: 10),
          // The verse, word by word, coloured by what the checker heard.
          Wrap(
            textDirection: TextDirection.rtl,
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 4,
            children: [
              for (final w in words)
                Text(
                  w.word,
                  textDirection: TextDirection.rtl,
                  style: TextStyle(
                    fontFamily: Fonts.arabic,
                    fontSize: 24,
                    height: 1.9,
                    letterSpacing: 0,
                    color: colorOf(w),
                    decoration: w.ok ? null : TextDecoration.underline,
                    decorationColor: colorOf(w),
                  ),
                ),
            ],
          ),
          for (final w in words)
            if (!w.ok || w.madd.isNotEmpty) ...[
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Icon(
                      w.ok ? Icons.check_circle_outline : (w.clearMistake ? Icons.error_outline : Icons.info_outline),
                      size: 18,
                      color: colorOf(w),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          w.word,
                          textDirection: TextDirection.rtl,
                          style: TextStyle(fontFamily: Fonts.arabic, fontSize: 18, letterSpacing: 0, color: colorOf(w)),
                        ),
                        for (final n in w.notes) Text(n.message, style: theme.textTheme.bodyMedium),
                        for (final m in w.madd) Text(m, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          const SizedBox(height: 12),
          Text(
            'Red: a clear mistake. Amber: a finer point of tajweed. '
            'This automatic check (Tajweed v2) can be wrong, and sometimes marks a word that was recited correctly. '
            'Your teacher has the final word.',
            style: theme.textTheme.bodySmall,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(onPressed: onEditServer, child: const Text('Checker address')),
          ),
        ],
      ),
    );
  }
}
