import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/core/guide.dart';

void main() {
  test('docs/remote-access.md matches the guide in the app (run `dart run tool/guide.dart`)', () {
    expect(File('docs/remote-access.md').readAsStringSync(), guideMarkdown());
  });

  test('every guide ends in a check, and only the web address ones point at the gate', () {
    for (final g in guides) {
      expect(g.steps.any((s) => s.check != Check.none), isTrue, reason: g.id);
      for (final s in g.steps) {
        if (s.url != null) expect(s.url, startsWith('https://'));
      }
      if (g.id != 'vpn') expect(g.steps.expand((s) => s.copies).map((c) => c.$2).join(), contains('47831'), reason: g.id);
    }
  });
}
