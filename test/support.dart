import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:twentynine/controller.dart';
import 'package:twentynine/store.dart';
import 'package:twentynine/ui/home_screen.dart';
import 'package:twentynine/ui/theme.dart';

Future<void> loadFonts() async {
  final manifest =
      jsonDecode(await rootBundle.loadString('FontManifest.json')) as List;
  for (final family in manifest.cast<Map<String, dynamic>>()) {
    final loader = FontLoader(family['family'] as String);
    for (final font in family['fonts'] as List) {
      loader.addFont(rootBundle.load((font as Map)['asset'] as String));
    }
    await loader.load();
  }
}

Future<Store> testStore([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues({'difficulty': 'easy', ...values});
  return Store.open();
}

void setScreen(WidgetTester tester, Size size, {double ratio = 1}) {
  tester.view
    ..physicalSize = size * ratio
    ..devicePixelRatio = ratio;
  addTearDown(tester.view.reset);
}

Widget app(Store store, {Widget? home, double textScale = 1}) =>
    ListenableBuilder(
      listenable: store,
      builder: (context, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: themeFor(store),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: home ?? HomeScreen(store: store, think: thinkInline),
      ),
    );
