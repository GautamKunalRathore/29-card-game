import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:twentynine/audio.dart';
import 'package:twentynine/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every sound and music file is bundled as Ogg', () async {
    for (final file in [
      ...Sfx.values.expand((s) => s.files),
      for (final m in MusicTrack.values)
        if (m != MusicTrack.off) m.file,
    ]) {
      final data = await rootBundle.load('assets/audio/$file.ogg');
      expect(
        String.fromCharCodes(data.buffer.asUint8List(data.offsetInBytes, 4)),
        'OggS',
        reason: file,
      );
    }
  });
}
