import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'features/search/search_screen.dart';
import 'features/search/voice_sheet.dart';
import 'features/surahs/surah_list_screen.dart';

class QuranApp extends StatefulWidget {
  const QuranApp({super.key});

  @override
  State<QuranApp> createState() => _QuranAppState();
}

class _QuranAppState extends State<QuranApp> {
  final _navigator = GlobalKey<NavigatorState>();

  /// The search opened by a headset's voice button, while it is open.
  Route<void>? _voiceSearch;

  @override
  void initState() {
    super.initState();
    if (!Platform.isAndroid) return;
    voiceChannel.setMethodCallHandler((call) async {
      if (call.method == 'voiceCommand') await _takeVoiceCommand();
    });
    // The button may have started the app.
    WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(_takeVoiceCommand()));
  }

  Future<void> _takeVoiceCommand() async {
    if (await voiceChannel.invokeMethod<bool>('takeVoiceCommand') != true) return;
    final navigator = _navigator.currentState;
    if (navigator == null) return;
    // Pressed again: start over, instead of piling up searches.
    if (_voiceSearch case final open? when open.isActive) {
      navigator.popUntil((r) => r == open || r.isFirst);
      navigator.removeRoute(open);
    }
    final route = MaterialPageRoute<void>(builder: (_) => const SearchScreen(handsFree: true));
    _voiceSearch = route;
    unawaited(navigator.push(route));
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Quran',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigator,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: const SurahListScreen(),
    );
  }
}
