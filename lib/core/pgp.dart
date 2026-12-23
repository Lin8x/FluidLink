import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart' as c;

/// The FluidLink release key, "FluidLink Releases" (lin8x.github@gmail.com).
/// Full fingerprint D7B0 166C 24E8 2FD9 5568 9BE1 F5C0 C909 943F E987, published in
/// docs/release-key.asc, docs/verify.md, the README and keys.openpgp.org.
const kReleaseFingerprint = 'D7B0166C24E82FD955689BE1F5C0C909943FE987';

/// Its Ed25519 public key (the 32 raw bytes inside the OpenPGP key).
const kReleaseKeyEd25519 = 'sAfKBs4ANd7EZEfTIZdVsEyGBnRmaSvQ2tfq/RzAij8=';

/// Checks a detached, armored OpenPGP signature (`SHA256SUMS.asc`) made by the release key.
/// Only what's needed is parsed (one v4 signature packet, EdDSA over SHA-256 or SHA-512); the
/// signature itself is checked by the `cryptography` package's Ed25519.
Future<bool> verifyDetached(List<int> data, String armored, {String publicKeyB64 = kReleaseKeyEd25519}) async {
  try {
    final sig = _dearmor(armored);
    final pkt = _firstPacket(sig, tag: 2);
    if (pkt == null || pkt[0] != 4) return false;
    final sigType = pkt[1], algo = pkt[2], hashAlgo = pkt[3];
    if (sigType != 0x00) return false; // binary document signature
    if (algo != 22 && algo != 27) return false; // EdDSA (legacy) or Ed25519
    final hashedLen = (pkt[4] << 8) | pkt[5];
    final hashedEnd = 6 + hashedLen;
    final unhashedLen = (pkt[hashedEnd] << 8) | pkt[hashedEnd + 1];
    var off = hashedEnd + 2 + unhashedLen;
    final left16 = [pkt[off], pkt[off + 1]];
    off += 2;
    Uint8List rs;
    if (algo == 22) {
      final r = _mpi(pkt, off);
      final s = _mpi(pkt, r.$2);
      rs = Uint8List.fromList([..._pad32(r.$1), ..._pad32(s.$1)]);
    } else {
      rs = Uint8List.fromList(pkt.sublist(off, off + 64));
    }
    final hashed = pkt.sublist(0, hashedEnd);
    final trailer = [
      0x04,
      0xff,
      ...[(hashed.length >> 24) & 0xff, (hashed.length >> 16) & 0xff, (hashed.length >> 8) & 0xff, hashed.length & 0xff],
    ];
    final input = [...data, ...hashed, ...trailer];
    final digest = switch (hashAlgo) {
      8 => sha256.convert(input).bytes,
      10 => sha512.convert(input).bytes,
      _ => null,
    };
    if (digest == null || digest[0] != left16[0] || digest[1] != left16[1]) return false;
    final pub = c.SimplePublicKey(base64.decode(publicKeyB64), type: c.KeyPairType.ed25519);
    return await c.Ed25519().verify(digest, signature: c.Signature(rs, publicKey: pub));
  } catch (_) {
    return false;
  }
}

List<int> _pad32(List<int> b) => b.length >= 32 ? b.sublist(b.length - 32) : [...List.filled(32 - b.length, 0), ...b];

(List<int>, int) _mpi(List<int> b, int off) {
  final bits = (b[off] << 8) | b[off + 1];
  final len = (bits + 7) ~/ 8;
  return (b.sublist(off + 2, off + 2 + len), off + 2 + len);
}

List<int> _dearmor(String text) {
  final lines = const LineSplitter().convert(text.trim());
  final start = lines.indexWhere((l) => l.startsWith('-----BEGIN PGP SIGNATURE'));
  final end = lines.indexWhere((l) => l.startsWith('-----END PGP SIGNATURE'));
  if (start < 0 || end < 0) throw const FormatException('not armored');
  var i = start + 1;
  while (i < end && lines[i].trim().isNotEmpty) {
    i++; // headers
  }
  final body = lines.sublist(i, end).map((l) => l.trim()).where((l) => l.isNotEmpty && !l.startsWith('=')).join();
  return base64.decode(body);
}

/// The body of the first packet with [tag].
List<int>? _firstPacket(List<int> d, {required int tag}) {
  var i = 0;
  while (i < d.length) {
    final t = d[i];
    if (t & 0x80 == 0) return null;
    int ptag, len, hl;
    if (t & 0x40 != 0) {
      ptag = t & 0x3f;
      final o = d[i + 1];
      if (o < 192) {
        len = o;
        hl = 2;
      } else if (o < 224) {
        len = ((o - 192) << 8) + d[i + 2] + 192;
        hl = 3;
      } else if (o == 255) {
        len = (d[i + 2] << 24) | (d[i + 3] << 16) | (d[i + 4] << 8) | d[i + 5];
        hl = 6;
      } else {
        return null; // partial lengths aren't used for signatures
      }
    } else {
      ptag = (t >> 2) & 0xf;
      final lt = t & 3;
      if (lt == 0) {
        len = d[i + 1];
        hl = 2;
      } else if (lt == 1) {
        len = (d[i + 1] << 8) | d[i + 2];
        hl = 3;
      } else if (lt == 2) {
        len = (d[i + 1] << 24) | (d[i + 2] << 16) | (d[i + 3] << 8) | d[i + 4];
        hl = 5;
      } else {
        len = d.length - i - 1;
        hl = 1;
      }
    }
    if (ptag == tag) return d.sublist(i + hl, i + hl + len);
    i += hl + len;
  }
  return null;
}
