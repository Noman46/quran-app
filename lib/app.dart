import 'package:material_ui/material_ui.dart';

import 'core/theme.dart';
import 'features/surahs/surah_list_screen.dart';

class QuranApp extends StatelessWidget {
  const QuranApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Quran',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      home: const SurahListScreen(),
    );
  }
}
