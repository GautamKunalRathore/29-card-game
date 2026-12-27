import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'audio.dart';
import 'store.dart';
import 'ui/home_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Plus Jakarta Sans',
    ], await rootBundle.loadString('assets/fonts/OFL.txt'));
  });
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks([
      'Playing card art',
    ], 'Court card artwork by Byron Knoll, released into the public domain.');
  });
  LicenseRegistry.addLicense(() async* {
    yield const LicenseEntryWithLineBreaks(
      ['Sound effects and music'],
      'Card sounds by Kenney (kenney.nl), CC0. "jazz improvisation looped" '
      'and "jazz aug 4 2021" by Alex McCulloch, CC0. "Bossa Nova" by Joth, '
      'CC0.',
    );
  });
  final store = await Store.open();
  runApp(TwentyNineApp(store: store, audio: DeviceAudio(store)));
}

class TwentyNineApp extends StatelessWidget {
  const TwentyNineApp({super.key, required this.store, required this.audio});
  final Store store;
  final GameAudio audio;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, home) => MaterialApp(
      title: '29 Card Game',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Look.from(store)),
      home: home,
    ),
    child: HomeScreen(store: store, audio: audio),
  );
}
