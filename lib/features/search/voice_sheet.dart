import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../core/providers.dart';
import '../../data/models.dart';
import '../../player/playback_controller.dart';

/// The Android side (MainActivity): the voice button of headsets, and the
/// Bluetooth permission.
const voiceChannel = MethodChannel('quran_app/voice');

/// Listens to the user and returns what they said, or null if they closed
/// it. Recitation pauses meanwhile, and goes on if nothing was said.
Future<String?> showVoiceSheet(BuildContext context, WidgetRef ref) async {
  final player = ref.read(playbackProvider.notifier);
  final wasPlaying = ref.read(playbackProvider).playing;
  if (wasPlaying) await player.pause();
  if (!context.mounted) return null;
  final said = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => const _VoiceSheet(),
  );
  if (said == null && wasPlaying) player.resume();
  return said;
}

class _VoiceSheet extends ConsumerStatefulWidget {
  const _VoiceSheet();

  @override
  ConsumerState<_VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends ConsumerState<_VoiceSheet> {
  final _speech = SpeechToText();

  /// The language last listened in, kept while the app is open.
  static bool _arabic = false;

  String _heard = '';
  String? _problem;
  bool _listening = false;
  bool _done = false;

  /// Counts the attempts, so what an earlier one still reports is ignored.
  int _attempt = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_listen());
  }

  @override
  void dispose() {
    _attempt++;
    _speech
      ..errorListener = null
      ..statusListener = null;
    unawaited(_speech.cancel());
    super.dispose();
  }

  Future<void> _listen() async {
    final attempt = ++_attempt;
    setState(() {
      _heard = '';
      _problem = null;
      _listening = false;
    });
    try {
      if (_speech.isListening) await _speech.cancel();
      // The speech package asks for this only along with the microphone,
      // which may have been allowed long ago for recording.
      if (Platform.isAndroid) await voiceChannel.invokeMethod<bool>('askBluetooth');
      final ready = await _speech.initialize();
      if (!mounted || attempt != _attempt) return;
      if (!ready) {
        return _fail(
          await _speech.hasPermission
              ? 'This phone has no speech recognition turned on.'
              : 'Allow the microphone for Quran in the phone’s settings to search by voice.',
        );
      }
      _speech
        ..errorListener = ((e) => _onError(attempt, e))
        ..statusListener = ((s) => _onStatus(attempt, s));
      final locale = await _locale();
      if (!mounted || attempt != _attempt) return;
      final names = [for (final s in ref.read(surahsProvider).value ?? const <SurahInfo>[]) s.englishName];
      await _speech.listen(
        onResult: (r) => _onResult(attempt, r),
        listenOptions: SpeechListenOptions(
          listenMode: ListenMode.search,
          localeId: locale,
          cancelOnError: true,
          listenFor: const Duration(seconds: 20),
          pauseFor: const Duration(seconds: 4),
          contextualPhrases: _arabic ? null : names.take(100).toList(),
        ),
      );
      if (mounted && attempt == _attempt && _problem == null) setState(() => _listening = true);
    } on Exception {
      if (attempt == _attempt) _fail('Could not start listening.');
    }
  }

  /// The phone's own kind of the chosen language, if it has one.
  Future<String> _locale() async {
    final code = _arabic ? 'ar' : 'en';
    bool matches(String id) => id.toLowerCase().split(RegExp('[-_]')).first == code;
    final system = (await _speech.systemLocale())?.localeId;
    if (system != null && matches(system)) return system;
    final all = [for (final l in await _speech.locales()) l.localeId].where(matches);
    final usual = _arabic ? 'sa' : 'us';
    return all.where((id) => id.toLowerCase().endsWith(usual)).firstOrNull ??
        all.firstOrNull ??
        (_arabic ? 'ar-SA' : 'en-US');
  }

  void _onResult(int attempt, SpeechRecognitionResult result) {
    if (!mounted || attempt != _attempt) return;
    setState(() => _heard = result.recognizedWords);
    if (result.finalResult) _finish();
  }

  void _onStatus(int attempt, String status) {
    if (!mounted || attempt != _attempt) return;
    if (status == SpeechToText.doneStatus) _finish();
  }

  void _onError(int attempt, SpeechRecognitionError error) {
    if (!mounted || attempt != _attempt) return;
    if (_heard.trim().isNotEmpty) return _finish();
    _fail(switch (error.errorMsg) {
      'error_no_match' || 'error_speech_timeout' || 'error_retry' => 'Didn’t catch that.',
      'error_permission' => 'Allow the microphone for Quran in the phone’s settings to search by voice.',
      'error_language_not_supported' ||
      'error_language_unavailable' => 'This phone cannot recognize ${_arabic ? 'Arabic' : 'English'} speech yet.',
      final m when m.contains('network') || m.contains('server') => 'Voice search needs a connection.',
      _ => 'Could not listen.',
    });
  }

  void _finish() {
    if (_done) return;
    final said = _heard.trim();
    if (said.isEmpty) return _fail(_problem ?? 'Didn’t catch that.');
    _done = true;
    Navigator.of(context).pop(said);
  }

  void _fail(String problem) {
    if (!mounted) return;
    setState(() {
      _problem = problem;
      _listening = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final problem = _problem;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              problem == null ? Icons.mic : Icons.mic_off,
              size: 48,
              color: _listening ? theme.colorScheme.primary : theme.colorScheme.outline,
            ),
            const SizedBox(height: 12),
            Text(
              problem ?? (_heard.isNotEmpty ? _heard : (_listening ? 'Listening…' : 'Getting ready…')),
              style: theme.textTheme.titleMedium,
              textAlign: TextAlign.center,
              textDirection: _arabic && _heard.isNotEmpty && problem == null ? TextDirection.rtl : TextDirection.ltr,
            ),
            const SizedBox(height: 8),
            Text(
              _arabic
                  ? 'Say a surah’s name, or a few words of a verse in Arabic.'
                  : 'Say “Surah Rahman”, “Kahf verse 10” or a word such as “patience”.',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: false, label: Text('English')),
                ButtonSegment(value: true, label: Text('Arabic')),
              ],
              selected: {_arabic},
              showSelectedIcon: false,
              onSelectionChanged: (s) {
                _arabic = s.first;
                unawaited(_listen());
              },
            ),
            if (problem != null) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => unawaited(_listen()),
                icon: const Icon(Icons.refresh),
                label: const Text('Try again'),
              ),
            ],
            const SizedBox(height: 12),
            Text(
              'Your phone’s speech service turns your voice into text, usually online.',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
