// Renders the icon drawings in assets/ to PNG, the source for every platform's app icon
// (scripts/icons.sh).   flutter test tool/render_icon_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

/// Drawing → where its picture goes, and how big.
const jobs = <(String, String, int)>[
  ('assets/logo.svg', 'assets/icon.png', 1024),
  ('assets/icon-foreground.svg', 'build/icon/foreground.png', 864),
  ('assets/icon-background.svg', 'build/icon/background.png', 864),
];

void main() {
  test('render icon', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final (from, to, size) in jobs) {
      final info = await vg.loadPicture(SvgStringLoader(File(from).readAsStringSync()), null);
      final rec = ui.PictureRecorder();
      final canvas = ui.Canvas(rec);
      canvas.scale(size / info.size.width);
      canvas.drawPicture(info.picture);
      final img = await rec.endRecording().toImage(size, size);
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      File(to)
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(png!.buffer.asUint8List());
    }
  });
}
