import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/core/pgp.dart';

/// The fixture was signed by the real release key with gpg.
void main() {
  final data = File('test/fixtures/SHA256SUMS').readAsBytesSync();
  final sig = File('test/fixtures/SHA256SUMS.asc').readAsStringSync();

  test('a good signature from the release key passes', () async {
    expect(await verifyDetached(data, sig), isTrue);
  });

  test('changed data is rejected', () async {
    final bad = [...data]..[0] ^= 1;
    expect(await verifyDetached(bad, sig), isFalse);
  });

  test('another key is rejected', () async {
    expect(await verifyDetached(data, sig, publicKeyB64: 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA='), isFalse);
  });

  test('garbage is rejected', () async {
    expect(await verifyDetached(data, 'not a signature'), isFalse);
  });
}
