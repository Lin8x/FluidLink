import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

/// One request the HTTPS server received, after its headers are read.
class Req {
  final HttpRequest raw;

  /// Came through the tunnel rather than from this network.
  final bool viaTunnel;
  Req(this.raw, {this.viaTunnel = false});
  String get method => raw.method;
  String get path => raw.uri.path;
  Map<String, String> get q => raw.uri.queryParameters;
  String? get id => raw.headers.value('x-fl-id');
  String? get key => raw.headers.value('x-fl-key');
  String get remote => raw.connectionInfo?.remoteAddress.address ?? '';

  Future<Map> json() async {
    final t = await utf8.decodeStream(raw);
    if (t.isEmpty) return {};
    final j = jsonDecode(t);
    return j is Map ? j : {};
  }
}

/// What a route answers: JSON, a file, bytes or a stream.
sealed class Res {
  const Res();
}

class JsonRes extends Res {
  final Object? body;
  final int status;
  const JsonRes(this.body, [this.status = 200]);
}

class FileRes extends Res {
  final String path;
  final String? type;
  final String? name;
  const FileRes(this.path, {this.type, this.name});
}

class BytesRes extends Res {
  final List<int> bytes;
  final String type;
  const BytesRes(this.bytes, this.type);
}

class StreamRes extends Res {
  final Stream<List<int>> stream;
  final int? length;
  final String type;

  /// Sent on as it comes (the shared screen), not collected into bigger pieces.
  final bool live;
  const StreamRes(this.stream, {this.length, this.type = 'application/octet-stream', this.live = false});
}

class HttpError implements Exception {
  final int status;
  final String message;
  HttpError(this.status, this.message);
  @override
  String toString() => message;
}

typedef Handler = Future<Res> Function(Req r);

/// The HTTPS server every FluidLink device runs. TLS uses this device's own certificate; the
/// other side pins it. Files stream straight from and to disk, so big transfers never sit in memory.
class Server {
  HttpServer? _http;
  HttpServer? _remote;
  int port = 0;

  /// The listener for traffic that came through a tunnel (this computer only). It never has the
  /// open linking routes: whether a request is remote depends on the listener, never on headers.
  int remotePort = 0;
  String? error;
  final Map<String, Handler> _open = {};
  final Map<String, Handler> _authed = {};

  /// Checks the device id and key on a request; returns the linked device's id or null.
  String? Function(Req r)? auth;

  void open(String method, String path, Handler h) => _open['$method $path'] = h;
  void route(String method, String path, Handler h) => _authed['$method $path'] = h;

  Future<void> start(String certPem, String keyPem, int first) async {
    final ctx = SecurityContext(withTrustedRoots: false)
      ..minimumTlsProtocolVersion = TlsProtocolVersion.tls1_3
      ..useCertificateChainBytes(utf8.encode(certPem))
      ..usePrivateKeyBytes(utf8.encode(keyPem));
    for (var p = first; p < first + 8; p++) {
      try {
        _http = await HttpServer.bindSecure(InternetAddress.anyIPv4, p, ctx);
        port = p;
        break;
      } catch (e) {
        error = '$e';
      }
    }
    final s = _http;
    if (s == null) return;
    error = null;
    s.idleTimeout = const Duration(minutes: 2);
    s.listen((rq) => _handle(rq).catchError((Object e) => _send(rq, JsonRes({'error': '$e'}, 500))));
    final r = _remote = await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, ctx);
    remotePort = r.port;
    r.idleTimeout = const Duration(minutes: 2);
    r.listen((rq) => _handle(rq, remote: true).catchError((Object e) => _send(rq, const JsonRes({}, 500))));
  }

  Future<void> _handle(HttpRequest rq, {bool remote = false}) async {
    final r = Req(rq, viaTunnel: remote);
    if (remote && auth?.call(r) == null) {
      await rq.drain<void>();
      return await _send(rq, const JsonRes({}, 401));
    }
    final k = '${rq.method} ${rq.uri.path}';
    try {
      final open = _open[k];
      if (open != null && !remote) return await _send(rq, await open(r));
      final h = _authed[k];
      if (h == null) {
        await rq.drain<void>();
        return await _send(rq, const JsonRes({'error': 'Not found'}, 404));
      }
      if (auth?.call(r) == null) {
        await rq.drain<void>();
        return await _send(rq, const JsonRes({'error': 'This device isn’t linked. Link it again.'}, 401));
      }
      return await _send(rq, await h(r));
    } on HttpError catch (e) {
      return _send(rq, JsonRes({'error': e.message}, e.status));
    } on FileSystemException catch (e) {
      return _send(rq, JsonRes({'error': e.osError?.message ?? e.message}, 400));
    }
  }

  Future<void> _send(HttpRequest rq, Res res) async {
    final out = rq.response;
    switch (res) {
      case JsonRes(:final body, :final status):
        out.statusCode = status;
        out.headers.contentType = ContentType.json;
        out.write(jsonEncode(body));
      case FileRes(:final path, :final type, :final name):
        final f = File(path);
        if (!await f.exists()) {
          out.statusCode = 404;
          out.headers.contentType = ContentType.json;
          out.write(jsonEncode({'error': 'Not found'}));
          break;
        }
        out.headers.contentType = ContentType.parse(type ?? 'application/octet-stream');
        out.contentLength = await f.length();
        if (name != null) out.headers.set('content-disposition', 'attachment; filename="${name.replaceAll('"', '')}"');
        await out.addStream(f.openRead());
      case BytesRes(:final bytes, :final type):
        out.headers.contentType = ContentType.parse(type);
        out.contentLength = bytes.length;
        out.add(bytes);
      case StreamRes(:final stream, :final length, :final type, :final live):
        if (live) out.bufferOutput = false;
        out.headers.contentType = ContentType.parse(type);
        if (length != null) out.contentLength = length;
        await out.addStream(stream);
    }
    await out.close();
  }

  Future<void> stop() async {
    await _http?.close(force: true);
    await _remote?.close(force: true);
  }
}

/// Compares two secrets without leaking how much of them matched.
bool sameSecret(String a, String b) {
  final x = sha256.convert(utf8.encode(a)).bytes, y = sha256.convert(utf8.encode(b)).bytes;
  var diff = 0;
  for (var i = 0; i < x.length; i++) {
    diff |= x[i] ^ y[i];
  }
  return diff == 0;
}

/// A queue of small events (notifications, clipboard, texts, new photos) that linked devices
/// wait on with long polling, so nothing polls in a loop.
class EventLog {
  final List<Map> _items = [];
  int _seq = 0;
  final _changed = StreamController<void>.broadcast();

  int get last => _seq;

  void add(String type, Map data) {
    _items.add({'seq': ++_seq, 'type': type, 'at': DateTime.now().millisecondsSinceEpoch, ...data});
    if (_items.length > 400) _items.removeRange(0, _items.length - 400);
    _changed.add(null);
  }

  /// Events after [after], waiting up to [wait] for the first one.
  Future<List<Map>> since(int after, {Duration wait = const Duration(seconds: 25)}) async {
    List<Map> pick() => _items.where((e) => (e['seq'] as int) > after).toList();
    var got = pick();
    if (got.isNotEmpty || after > _seq) return got;
    try {
      await _changed.stream.first.timeout(wait);
    } on TimeoutException {
      return const [];
    }
    return pick();
  }
}
