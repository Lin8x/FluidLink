// Renders assets/logo.svg to a 1024 px PNG (assets/icon.png), the source for every
// platform's app icon (scripts/icons.sh).   flutter test tool/render_icon_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('render icon', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final svg = File('assets/logo.svg').readAsStringSync();
    final info = await vg.loadPicture(SvgStringLoader(svg), null);
    const size = 1024;
    final rec = ui.PictureRecorder();
    final canvas = ui.Canvas(rec);
    canvas.scale(size / info.size.width);
    canvas.drawPicture(info.picture);
    final img = await rec.endRecording().toImage(size, size);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('assets/icon.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}
