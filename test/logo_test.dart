import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/ui/widgets.dart';
import 'package:material_ui/material_ui.dart';

/// The logo inside the app must look like the app icon on the desktop.
void main() {
  testWidgets('the in-app logo matches the app icon', (t) async {
    const size = 64.0;
    final key = GlobalKey();
    await t.pumpWidget(
      Center(
        child: RepaintBoundary(
          key: key,
          child: const Logo(size: size),
        ),
      ),
    );
    await t.runAsync(() => precacheImage(const AssetImage('assets/icon.png'), key.currentContext!));
    await t.pumpAndSettle();
    final shown = await t.runAsync(() async {
      final img = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
      return (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    });
    final icon = await t.runAsync(() async {
      final codec = await ui.instantiateImageCodec(File('assets/icon.png').readAsBytesSync(), targetWidth: size.toInt(), targetHeight: size.toInt());
      final img = (await codec.getNextFrame()).image;
      return (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    });
    final a = Uint8List.sublistView(shown!), b = Uint8List.sublistView(icon!);
    expect(a.length, b.length);
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff += (a[i] - b[i]).abs();
    }
    final mean = diff / a.length;
    expect(mean, lessThan(6), reason: 'average difference per channel: $mean');
  });
}
