import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../core/engine.dart';

/// A picture from a linked device (photo thumbnails, app icons), fetched over its pinned
/// HTTPS connection and kept in Flutter's bounded image cache.
@immutable
class PeerImage extends ImageProvider<PeerImage> {
  final PeerConn conn;
  final String path;
  final Map<String, String> query;
  const PeerImage(this.conn, this.path, this.query);

  @override
  Future<PeerImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(PeerImage key, ImageDecoderCallback decode) => MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    final c = conn.client;
    if (c == null || !conn.online) throw StateError('offline');
    final rs = await c.download(path, query);
    final b = BytesBuilder(copy: false);
    await for (final chunk in rs) {
      b.add(chunk);
    }
    final bytes = b.takeBytes();
    if (bytes.isEmpty) throw StateError('empty');
    return decode(await ui.ImmutableBuffer.fromUint8List(Uint8List.fromList(bytes)));
  }

  @override
  bool operator ==(Object other) => other is PeerImage && other.conn.peer.id == conn.peer.id && other.path == path && mapEquals(other.query, query);

  @override
  int get hashCode => Object.hash(conn.peer.id, path, Object.hashAllUnordered(query.entries.map((e) => '${e.key}=${e.value}')));
}
