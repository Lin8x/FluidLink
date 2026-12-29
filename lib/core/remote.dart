import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'server.dart';
import 'util.dart';

/// Connecting away from home.
///
/// One linked computer that stays on is the meeting point. A tunnel (Cloudflare, Pangolin, frp,
/// ngrok, a reverse proxy…) carries plain WebSockets to [RemoteGate] on that computer, and inside
/// each WebSocket runs the same certificate-pinned TLS the devices use at home. The tunnel only
/// ever sees that encrypted stream, so changing or losing it never touches the links.
///
/// The gate listens on this computer only (127.0.0.1) and answers nothing but a WebSocket with a
/// valid [knock], so strangers get an empty 404: no data, no version, no app name.

/// Where the tunnel must send its traffic on the meeting-point computer.
const kRemotePort = 47831;
const kRemotePath = '/link';
const _knockHeader = 'x-knock';
const _streamHeader = 'x-stream';

/// Proves to the gate that this is a linked device, without sending its secret: a time, a random
/// value and an HMAC-SHA256 of both (and of [stream]) under the link's secret.
String knock(String secret, {String stream = '', DateTime? at, String? nonce}) {
  final t = (at ?? DateTime.now()).millisecondsSinceEpoch;
  final n = nonce ?? randomId();
  return '$t.$n.${_mac(secret, '$t', n, stream)}';
}

String _mac(String secret, String t, String n, String stream) => Hmac(sha256, utf8.encode(secret)).convert(utf8.encode('fluidlink-knock-v1|$t|$n|$stream')).toString();

/// Checks knocks: right secret, at most two minutes old, and never seen before.
class KnockCheck {
  static const window = Duration(minutes: 2);
  final _seen = <String, int>{};

  /// The id whose secret made [value], or null.
  String? check(String? value, Map<String, String> secrets, {String stream = ''}) {
    final p = (value ?? '').split('.');
    if (p.length != 3 || p[1].length != 32) return null;
    final t = int.tryParse(p[0]), now = DateTime.now().millisecondsSinceEpoch;
    if (t == null || (now - t).abs() > window.inMilliseconds) return null;
    String? who;
    for (final e in secrets.entries) {
      if (sameSecret(p[2], _mac(e.value, p[0], p[1], stream))) who = e.key;
    }
    if (who == null) return null;
    _seen.removeWhere((_, until) => until < now);
    if (_seen.containsKey(p[1])) return null; // replayed
    _seen[p[1]] = t + window.inMilliseconds;
    return who;
  }
}

/// Copies bytes both ways between a WebSocket and a socket until either side ends.
Future<void> pipe(WebSocket ws, Socket s) async {
  s.setOption(SocketOption.tcpNoDelay, true);
  ws.pingInterval = const Duration(seconds: 25); // tunnels drop quiet connections
  final up = ws.addStream(s).catchError((_) {});
  final down = s.addStream(ws.where((m) => m is List<int>).cast<List<int>>()).catchError((_) {});
  await Future.any([up, down]);
  s.destroy();
  // The WebSocket can't be closed while it is still copying from the socket.
  await up.timeout(const Duration(seconds: 2), onTimeout: () {});
  try {
    unawaited(ws.close().catchError((_) => null));
  } catch (_) {}
}

/// The outer address, `https://host[:port]`, or null when [text] isn't one.
Uri? remoteUrl(String text) {
  final t = text.trim();
  final u = Uri.tryParse(t.contains('://') ? t : 'https://$t');
  if (u == null || u.scheme != 'https' || u.host.isEmpty || u.userInfo.isNotEmpty || t.contains(' ')) return null;
  if (!u.host.contains('.')) return null;
  return Uri(scheme: 'https', host: u.host, port: u.hasPort ? u.port : null);
}

/// A saved address, back as a Uri (tests also use `http://127.0.0.1:port`).
Uri? remoteUrlOf(String s) => allowPlainLoopback && s.startsWith('http://127.0.0.1') ? Uri.parse(s) : remoteUrl(s);

/// Says in plain words why [url] doesn't reach a gate, or null when it does.
Future<String?> probeAddress(Uri url, String secret) async {
  try {
    final ws = await _open(url, {_knockHeader: knock(secret)});
    unawaited(ws.close());
    return null;
  } on HandshakeException {
    return 'The address answers, but its security certificate isn’t ready or isn’t valid. New addresses can take a few minutes.';
  } on SocketException catch (e) {
    return e.osError == null || '$e'.contains('lookup')
        ? 'That address doesn’t exist yet. Check the spelling, or wait a few minutes if you just made it.'
        : 'Nothing answers at that address. Check that the tunnel is running.';
  } on TimeoutException {
    return 'The address took too long to answer. Check that the tunnel is running.';
  } on WebSocketException {
    return 'The address answers, but it doesn’t lead to FluidLink on this computer. Check that the tunnel goes to localhost:$kRemotePort.';
  } catch (_) {
    return 'Couldn’t reach that address. Check that the tunnel is running.';
  }
}

/// Only for tests, which have no public certificate: allows `ws://127.0.0.1`.
bool allowPlainLoopback = false;

Future<WebSocket> _open(Uri base, Map<String, String> headers) {
  final plain = allowPlainLoopback && base.host == '127.0.0.1';
  final u = base.replace(scheme: plain ? 'ws' : 'wss', path: kRemotePath);
  // The provider's own certificate is checked the normal way here; the pinned check is inside.
  return WebSocket.connect(u.toString(), headers: headers, compression: CompressionOptions.compressionOff).timeout(const Duration(seconds: 12));
}

/// A private door on this device: whatever connects to [port] comes out at the other end.
class Relay {
  final ServerSocket _sock;
  final Future<WebSocket> Function() _dial;
  final _socks = <Socket>{};
  Relay._(this._sock, this._dial) {
    _sock.listen((s) async {
      _socks.add(s);
      try {
        final ws = await _dial();
        await pipe(ws, s);
      } catch (_) {
        s.destroy();
      } finally {
        _socks.remove(s);
      }
    }, onError: (_) {});
  }

  int get port => _sock.port;

  static Future<Relay> _start(Future<WebSocket> Function() dial) async => Relay._(await ServerSocket.bind(InternetAddress.loopbackIPv4, 0), dial);

  /// Out through the tunnel at [url], to the meeting-point computer.
  static Future<Relay> out(Uri url, String secret) => _start(() => _open(url, {_knockHeader: knock(secret)}));

  void close() {
    unawaited(_sock.close());
    for (final s in _socks.toList()) {
      s.destroy();
    }
  }
}

/// On the device that is out: answers when the meeting-point computer asks for a stream back, so
/// a phone never has to accept a connection from the internet.
Future<void> answerDial(Uri url, String secret, String stream, int localPort) async {
  final ws = await _open(url, {_knockHeader: knock(secret, stream: stream), _streamHeader: stream});
  try {
    await pipe(ws, await Socket.connect(InternetAddress.loopbackIPv4, localPort));
  } catch (_) {
    unawaited(ws.close());
  }
}

/// The meeting point's door for the tunnel.
class RemoteGate {
  /// The link secrets of the devices allowed in, by device id.
  final Map<String, String> Function() secrets;

  /// The TLS port remote streams go to: its own listener, which has no linking routes.
  final int Function() tlsPort;
  RemoteGate({required this.secrets, required this.tlsPort});

  final _knocks = KnockCheck();
  HttpServer? _http;
  String? error;
  int get port => _http?.port ?? 0;
  bool get on => _http != null;

  final _wanted = <String, (String, Completer<WebSocket>)>{}; // stream id → device, waiting side
  final _queues = <String, _DialQueue>{};
  final _live = <String, Set<Socket>>{};

  Future<void> start({int port = kRemotePort}) async {
    if (_http != null) return;
    try {
      _http = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
      error = null;
    } catch (e) {
      error = 'Port $port is already in use on this computer';
      return;
    }
    _http!
      ..serverHeader = null
      ..defaultResponseHeaders.clear()
      ..listen((r) => unawaited(_handle(r).catchError((_) {})), onError: (_) {});
  }

  Future<void> stop() async {
    final h = _http;
    _http = null;
    for (final id in _live.keys.toList()) {
      cut(id);
    }
    await h?.close(force: true);
  }

  /// Ends every open stream of a removed device.
  void cut(String id) {
    for (final s in _live.remove(id) ?? const <Socket>{}) {
      s.destroy();
    }
    _queues.remove(id);
  }

  Future<void> _handle(HttpRequest r) async {
    final stream = r.headers.value(_streamHeader) ?? '';
    final who = r.uri.path == kRemotePath && WebSocketTransformer.isUpgradeRequest(r) ? _knocks.check(r.headers.value(_knockHeader), secrets(), stream: stream) : null;
    if (who == null) {
      r.response.statusCode = 404;
      await r.response.close();
      return;
    }
    final want = stream.isEmpty ? null : _wanted[stream];
    if (stream.isNotEmpty && (want == null || want.$1 != who)) {
      r.response.statusCode = 404;
      await r.response.close();
      return;
    }
    final ws = await WebSocketTransformer.upgrade(r, compression: CompressionOptions.compressionOff);
    if (want != null) {
      _wanted.remove(stream);
      if (!want.$2.isCompleted) {
        want.$2.complete(ws);
      } else {
        await ws.close();
      }
      return;
    }
    Socket? s;
    try {
      s = await Socket.connect(InternetAddress.loopbackIPv4, tlsPort());
      _live.putIfAbsent(who, () => {}).add(s);
      await pipe(ws, s);
    } catch (_) {
      if (s == null) unawaited(ws.close());
    } finally {
      _live[who]?.remove(s);
    }
  }

  /// The device is out and listening for stream requests (it asked within the last while).
  bool reachable(String id) => _queues[id]?.listening ?? false;

  /// Waits (long poll) for streams the device [id] should open.
  Future<List<String>> dials(String id, {Duration wait = const Duration(seconds: 25)}) => _queues.putIfAbsent(id, _DialQueue.new).take(wait);

  /// A door to a device that is out: each connection asks it for a new stream.
  Future<Relay> back(String id) => Relay._start(() async {
    final stream = randomId(32), c = Completer<WebSocket>();
    _wanted[stream] = (id, c);
    _queues.putIfAbsent(id, _DialQueue.new).add(stream);
    try {
      return await c.future.timeout(const Duration(seconds: 12));
    } catch (_) {
      _wanted.remove(stream);
      if (!c.isCompleted) c.completeError(TimeoutException('no answer'));
      rethrow;
    }
  });
}

class _DialQueue {
  final _items = Queue<String>();
  Completer<void>? _wake;
  DateTime _last = DateTime(0);
  bool get listening => _wake != null || DateTime.now().difference(_last) < const Duration(seconds: 20);

  void add(String s) {
    _items.add(s);
    if (_wake?.isCompleted == false) _wake!.complete();
  }

  Future<List<String>> take(Duration wait) async {
    if (_items.isEmpty) {
      final w = _wake ??= Completer<void>();
      await w.future.timeout(wait, onTimeout: () {});
      if (identical(_wake, w)) _wake = null;
    }
    _last = DateTime.now();
    final out = _items.toList();
    _items.clear();
    return out;
  }
}
