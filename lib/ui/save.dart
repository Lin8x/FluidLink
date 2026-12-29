import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:qr/qr.dart';

import '../app.dart';
import 'widgets.dart';

/// Copy, Save picture and Save file for a code that must stay on this device.
class SaveRow extends StatelessWidget {
  final String what, text, copy;
  final Future<Uint8List> Function() picture;
  const SaveRow({super.key, required this.what, required this.text, required this.copy, required this.picture});

  @override
  Widget build(BuildContext context) {
    Future<void> save(String folder, String ext, Future<List<int>> Function() data) async {
      try {
        final f = await savePrivate(folder, 'FluidLink $what', ext, await data());
        if (context.mounted) snack(context, 'Saved in $folder as ${p.basename(f.path)}');
      } catch (_) {
        if (context.mounted) snack(context, 'Couldn’t save it in $folder. Copy it instead.');
      }
    }

    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        Btn(
          'Copy',
          small: true,
          icon: Icons.content_copy_rounded,
          onTap: () async {
            await clips.copyPrivate(copy);
            if (context.mounted) snack(context, 'Copied. It stays on this device and clears in a minute.');
          },
        ),
        Btn('Save picture', small: true, icon: Icons.image_rounded, onTap: () => save('Pictures', 'png', picture)),
        Btn('Save file', small: true, icon: Icons.description_rounded, onTap: () => save('Documents', 'txt', () async => utf8.encode(text))),
      ],
    );
  }
}

/// Writes to the user's Pictures or Documents folder, never over another file.
Future<File> savePrivate(String folder, String name, String ext, List<int> data) async {
  final dir = Directory(await _folder(folder));
  await dir.create(recursive: true);
  for (var i = 1; ; i++) {
    final f = File(p.join(dir.path, '$name${i == 1 ? '' : ' $i'}.$ext'));
    if (await f.exists()) continue;
    await f.writeAsBytes(data, flush: true);
    if (Platform.isLinux || Platform.isMacOS) await Process.run('chmod', ['600', f.path]);
    return f;
  }
}

Future<String> _folder(String name) async {
  if (Platform.isAndroid) return '/storage/emulated/0/$name';
  if (Platform.isLinux) {
    try {
      final r = await Process.run('xdg-user-dir', [name.toUpperCase()]);
      final d = '${r.stdout}'.trim();
      if (r.exitCode == 0 && d.isNotEmpty) return d;
    } catch (_) {}
  }
  return p.join(Platform.environment[Platform.isWindows ? 'USERPROFILE' : 'HOME'] ?? '.', name);
}

/// The QR code as a picture, with the white border scanners need.
Future<Uint8List> qrPicture(String data) async {
  final img = QrImage(QrCode(payload: QrPayload.fromString(data), errorCorrectLevel: QrErrorCorrectLevel.medium));
  const cell = 12.0;
  final n = img.moduleCount, size = (n + 8) * cell;
  final rec = ui.PictureRecorder(), c = Canvas(rec);
  c.drawRect(Rect.fromLTWH(0, 0, size, size), Paint()..color = Colors.white);
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      if (img.isDark(y, x)) c.drawRect(Rect.fromLTWH((x + 4) * cell, (y + 4) * cell, cell, cell), Paint()..color = Colors.black);
    }
  }
  final pic = await rec.endRecording().toImage(size.toInt(), size.toInt());
  return (await pic.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}
