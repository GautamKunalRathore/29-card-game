import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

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
  runApp(TwentyNineApp(store: await Store.open()));
}

class TwentyNineApp extends StatelessWidget {
  const TwentyNineApp({super.key, required this.store});
  final Store store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, home) => MaterialApp(
      title: '29 Card Game',
      debugShowCheckedModeBanner: false,
      theme: themeFor(store),
      home: home,
    ),
    child: HomeScreen(store: store),
  );
}
