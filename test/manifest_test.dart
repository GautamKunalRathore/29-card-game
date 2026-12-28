import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('nothing that changes on the phone restarts a match', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final handled = RegExp('android:configChanges="([^"]+)"')
        .firstMatch(manifest)![1]!
        .split('|');
    // Android closes and reopens the window for every change left out, and
    // then the table is gone. New wallpaper colours come as assetsPaths.
    expect(
      handled,
      containsAll([
        'assetsPaths',
        'colorMode',
        'density',
        'fontScale',
        'fontWeightAdjustment',
        'grammaticalGender',
        'keyboard',
        'keyboardHidden',
        'layoutDirection',
        'locale',
        'mcc',
        'mnc',
        'navigation',
        'orientation',
        'screenLayout',
        'screenSize',
        'smallestScreenSize',
        'touchscreen',
        'uiMode',
      ]),
    );
  });
}
