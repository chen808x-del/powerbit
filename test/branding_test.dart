import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('generated launcher icons have the expected dimensions', () {
    final expected = {
      'android/app/src/main/res/mipmap-mdpi/ic_launcher.png': 48,
      'android/app/src/main/res/mipmap-hdpi/ic_launcher.png': 72,
      'android/app/src/main/res/mipmap-xhdpi/ic_launcher.png': 96,
      'android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png': 144,
      'android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png': 192,
      'assets/branding/powerbit-icon-1024.png': 1024,
    };

    for (final entry in expected.entries) {
      final size = _pngSize(File(entry.key).readAsBytesSync());
      expect(size.$1, entry.value, reason: '${entry.key} width');
      expect(size.$2, entry.value, reason: '${entry.key} height');
    }

    expect(
      File('android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml')
          .existsSync(),
      isTrue,
    );
    expect(
      File('android/app/src/main/res/mipmap-xxxhdpi/ic_launcher_foreground.png')
          .existsSync(),
      isTrue,
    );
    expect(
      File('android/app/src/main/res/mipmap-xxxhdpi/ic_launcher_round.png')
          .existsSync(),
      isTrue,
    );
  });

  test('platform metadata uses powerbit branding and multi-size icon', () {
    expect(
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
      allOf(contains('android:label="powerbit"'), contains('roundIcon')),
    );
    expect(
      File('windows/runner/main.cpp').readAsStringSync(),
      contains('L"powerbit"'),
    );
    expect(
      File('windows/runner/Runner.rc').readAsStringSync(),
      allOf(
        contains('"FileDescription", "powerbit"'),
        contains('"ProductName", "powerbit"'),
      ),
    );
    expect(
      File('installer/windows.iss').readAsStringSync(),
      allOf(
        contains('#define MyAppName "powerbit"'),
        contains('powerbit-Setup-'),
      ),
    );

    final ico = File('windows/runner/resources/app_icon.ico').readAsBytesSync();
    expect(ico.length, greaterThan(10000));
    expect(ByteData.sublistView(ico).getUint16(2, Endian.little), 1);
    expect(
      ByteData.sublistView(ico).getUint16(4, Endian.little),
      greaterThanOrEqualTo(7),
    );
  });
}

(int, int) _pngSize(Uint8List bytes) {
  final data = ByteData.sublistView(bytes);
  const signature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
  expect(bytes.take(8), orderedEquals(signature));
  return (data.getUint32(16, Endian.big), data.getUint32(20, Endian.big));
}
