import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/providers.dart';
import 'data/local_store.dart';
import 'player/media_buttons.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _registerFontLicenses();
  // Keeps audio playing with the screen off and adds lock-screen controls.
  installMediaButtons();
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.quranapp.quran_app.channel.audio',
    androidNotificationChannelName: 'Quran playback',
    androidNotificationOngoing: true,
  );
  final prefs = await SharedPreferences.getInstance();
  runApp(ProviderScope(overrides: [localStoreProvider.overrideWithValue(LocalStore(prefs))], child: const QuranApp()));
}

void _registerFontLicenses() {
  for (final f in const ['AmiriQuran', 'Inter']) {
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks([f], await rootBundle.loadString('assets/fonts/OFL-$f.txt'));
    });
  }
}
