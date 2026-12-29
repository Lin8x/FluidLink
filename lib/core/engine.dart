import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'clip.dart';
import 'client.dart';
import 'discovery.dart';
import 'host.dart';
import 'lock.dart';
import 'native.dart';
import 'remote.dart';
import 'server.dart';
import 'store.dart';
import 'util.dart';

const kVersion = String.fromEnvironment('FL_VERSION', defaultValue: '0.1.0');

/// Someone wants to link with this device; shown as "Link X?" with the code.
class PairPrompt {
  final String pairId;
  final String name;
  final String kind;
  final String code;

  /// What the new device may use here, chosen before saying yes.
  Perms perms = Perms();
  final Completer<bool> answer = Completer();

  /// The asking device's id.
  final String from;
  PairPrompt(this.pairId, this.name, this.kind, this.code, {this.from = ''});
}

/// Linking from this side: shows the code until the other device says yes or no.
class PairAttempt extends ChangeNotifier {
  String name;
  String kind;
  String? code;
  String status = 'connecting'; // connecting | waiting | approved | declined | failed
  String? error;
  Peer? peer;
  PairAttempt(this.name, this.kind);
  void set(String s, [String? e]) {
    status = s;
    error = e;
    notifyListeners();
  }
}

class _PairSession {
  final String id;
  final Map req;
  final String nonce;
  final String remote;
  final DateTime started = DateTime.now();
  String? code;
  String status = 'pending';
  final Completer<void> decided = Completer();
  _PairSession(this.id, this.req, this.nonce, this.remote);
}

/// A one-time code shown with the QR code and the typed address. Valid for 10 minutes, once.
class Invite {
  final String code;
  final DateTime until;
  Invite(this.code, this.until);
  bool get valid => DateTime.now().isBefore(until);
}

/// A notification from a linked device, shown in the notifications panel.
class RemoteNotif {
  final String peerId;
  final Map data;
  RemoteNotif(this.peerId, this.data);
  String get key => '${data['key']}';
  String get app => '${data['app'] ?? data['pkg'] ?? ''}';
  String get pkg => '${data['pkg'] ?? ''}';
  String get title => '${data['title'] ?? ''}';
  String get text => '${data['text'] ?? ''}';
  bool get canReply => data['reply'] == true;
  DateTime get when => DateTime.fromMillisecondsSinceEpoch((data['time'] as num?)?.toInt() ?? 0);
}

/// One line of the connection test: true, false, or null for "doesn't apply".
class TestRow {
  final String name, text;
  final bool? ok;
  final bool route;
  const TestRow(this.name, this.ok, this.text, {this.route = false});
}

/// One way that worked to reach a device.
class _Route {
  final PeerClient client;
  final Map status;
  final int ms;
  final String? direct;
  final Relay? relay;
  _Route(this.client, this.status, this.ms, this.direct, this.relay);

  /// Counts only once the other side has proved its pinned certificate and accepted our key.
  static Future<_Route> open(PeerConn c, String host, int port, String? direct, Relay? relay) async {
    final cl = PeerClient(host: host, port: port, expectFingerprint: c.peer.fingerprint, selfId: c.engine.me.id, secret: c.peer.secret);
    final t0 = DateTime.now();
    try {
      final s = await cl.get('/v1/status', timeout: Duration(seconds: relay == null ? 5 : 15)) as Map;
      return _Route(cl, s, DateTime.now().difference(t0).inMilliseconds, direct, relay);
    } catch (_) {
      cl.close();
      relay?.close();
      rethrow;
    }
  }

  void close() {
    client.close();
    relay?.close();
  }
}

/// One linked device as this one sees it: where it is, whether it answers, and what it shares.
class PeerConn extends ChangeNotifier {
  final Engine engine;
  final Peer peer;
  PeerClient? client;
  String? host;
  int port;
  int _livePort = 0;
  bool online = false;
  bool connecting = false;
  String link = ''; // Wi-Fi | VPN | USB cable | Internet | Away from home
  Relay? _relay;
  bool _dialing = false;

  /// Connected through the tunnel rather than directly.
  bool get remote => _relay != null;
  int? latencyMs;
  Map status = {};
  final List<RemoteNotif> notifs = [];
  int _cursor = 0;
  bool _running = false;
  Timer? _retry;
  int _fails = 0;
  final _changes = StreamController<Map>.broadcast();

  PeerConn(this.engine, this.peer) : port = peer.port;

  /// Events from this device: texts, new photos, clipboard changes, notifications.
  Stream<Map> get changes => _changes.stream;

  List<String> get caps => List<String>.from(status['caps'] ?? const []);
  bool can(String cap) => caps.contains(cap);
  int? get battery => (status['battery']?['level'] as num?)?.toInt();
  bool get charging => status['battery']?['charging'] == true;
  int get free => (status['free'] as num?)?.toInt() ?? -1;
  String get model => '${status['model'] ?? peer.model ?? ''}';

  void start() {
    if (_running) return;
    _running = true;
    unawaited(_loop());
  }

  void stop() {
    _running = false;
    _retry?.cancel();
    client?.close();
    client = null;
    _relay?.close();
    _relay = null;
    online = false;
  }

  /// Tries again now (the device was just seen nearby, or the person asked).
  void poke() {
    if (!online && !connecting) {
      _retry?.cancel();
      _fails = 0;
      if (!_running) start();
      unawaited(_loop());
    }
  }

  List<String> _candidates() {
    final near = engine.discovery.devices[peer.id];
    return {if (near != null) near.address, ...peer.addresses.reversed}.toList();
  }

  /// Every way to reach this device, best first: this network, a VPN, then the tunnel. They
  /// start almost together, each kind 300 ms after the one before it, and the first that proves
  /// the device's pinned certificate wins.
  Future<bool> _connect() async {
    if (connecting) return online;
    connecting = true;
    notifyListeners();
    try {
      final near = engine.discovery.devices[peer.id];
      if (near != null) port = near.port;
      final direct = _candidates();
      if (engine.settings.noPublic) direct.removeWhere((h) => _linkOf(h) == 'Internet');
      final tries = [
        for (final h in direct)
          _tryDirect(
            h,
            Duration(
              milliseconds: switch (_linkOf(h)) {
                'VPN' => 300,
                'Internet' => 600,
                _ => 0,
              },
            ),
          ),
        if (_canRemote) _tryRemote(const Duration(milliseconds: 600)),
      ];
      if (tries.isEmpty) return false;
      final won = _firstOk(tries);
      // Losers that answer later are closed again.
      won.then((w) {
        for (final t in tries) {
          t.then((r) {
            if (!identical(r, w)) r.close();
          }, onError: (_) {});
        }
      }, onError: (_) {});
      final route = await won;
      if (!_running) {
        route.close();
        return false;
      }
      _use(route);
      return true;
    } catch (_) {
      return false;
    } finally {
      connecting = false;
      notifyListeners();
    }
  }

  bool get _canRemote => !engine.settings.noPublic && (peer.remote != null || engine.gate.reachable(peer.id));

  Future<_Route> _tryDirect(String h, Duration after) async {
    if (after > Duration.zero) await Future.delayed(after);
    return _Route.open(this, h, port, h, null);
  }

  Future<_Route> _tryRemote(Duration after) async {
    if (after > Duration.zero) await Future.delayed(after);
    final relay = await _relayTo();
    return _Route.open(this, '127.0.0.1', relay.port, null, relay);
  }

  Future<Relay> _relayTo() async {
    final url = peer.remote == null ? null : remoteUrlOf(peer.remote!);
    return url != null ? await Relay.out(url, peer.secret) : await engine.gate.back(peer.id);
  }

  /// Tries one way without using it: whether it worked, how long it took, or why not
  /// ("wrong" device, "refused" by it, "none" for no answer).
  Future<(bool, int, String)> _probe(String? host, Future<Relay> Function()? relay) async {
    Relay? door;
    PeerClient? cl;
    try {
      door = await relay?.call();
      cl = PeerClient(host: host ?? '127.0.0.1', port: door?.port ?? port, expectFingerprint: peer.fingerprint, selfId: engine.me.id, secret: peer.secret);
      final t0 = DateTime.now();
      await cl.get('/v1/status', timeout: Duration(seconds: door == null ? 4 : 15));
      return (true, DateTime.now().difference(t0).inMilliseconds, '');
    } catch (e) {
      if (e is PeerError && e.status == 401) return (false, 0, 'refused');
      return (false, 0, cl?.seenFingerprint != null && cl!.seenFingerprint != peer.fingerprint ? 'wrong' : 'none');
    } finally {
      cl?.close();
      door?.close();
    }
  }

  void _use(_Route r) {
    client?.close();
    _relay?.close();
    _relay = r.relay;
    client = r.client;
    host = r.client.host;
    _livePort = r.client.port;
    status = r.status;
    latencyMs = r.ms;
    link = r.relay != null ? 'Away from home' : _linkOf(r.direct!);
    online = true;
    _fails = 0;
    peer.lastSeen = DateTime.now();
    final h = r.direct;
    if (h != null && !peer.addresses.contains(h)) {
      peer.addresses.add(h);
    }
    if (status['model'] != null) peer.model = '${status['model']}';
    if (status['name'] != null) peer.ownName = '${status['name']}';
    if (status.containsKey('remote')) peer.remote = status['remote'] as String?;
    // Its other addresses (a VPN, another network), told over the encrypted connection.
    for (final a in List.from(status['addresses'] as List? ?? const []).whereType<String>().take(8)) {
      if (InternetAddress.tryParse(a) != null && _linkOf(a) != 'Internet' && _linkOf(a) != 'USB cable' && !peer.addresses.contains(a)) peer.addresses.insert(0, a);
    }
    while (peer.addresses.length > 8) {
      peer.addresses.removeAt(0);
    }
    unawaited(engine.store.savePeers().catchError((_) {}));
    unawaited(_loadNotifs());
    if (r.relay != null && peer.remote != null) unawaited(_answerDials());
    engine.notifyListeners();
  }

  /// Ends the current connection; the loop looks for another way.
  void drop() {
    client?.close();
    client = null;
    _relay?.close();
    _relay = null;
    online = false;
    notifyListeners();
  }

  /// While this device is out, the meeting-point computer can ask it for streams back.
  Future<void> _answerDials() async {
    if (_dialing) return;
    _dialing = true;
    try {
      while (_running && online && remote) {
        final url = remoteUrlOf(peer.remote ?? '');
        if (url == null) return;
        try {
          final r = await client!.get('/v1/dial', timeout: const Duration(seconds: 40)) as Map;
          for (final s in List<String>.from(r['streams'] ?? const [])) {
            unawaited(answerDial(url, peer.secret, s, engine.server.remotePort).catchError((_) {}));
          }
        } catch (_) {
          await Future.delayed(const Duration(seconds: 3)); // the main connection notices a real drop
        }
      }
    } finally {
      _dialing = false;
    }
  }

  /// Back on the same network while connected through the tunnel: move to the direct route.
  Future<void> _tryBetter() async {
    final near = engine.discovery.devices[peer.id];
    if (!online || !remote || near == null || connecting) return;
    connecting = true;
    try {
      final r = await _Route.open(this, near.address, near.port, near.address, null);
      port = near.port;
      _use(r);
    } catch (_) {
    } finally {
      connecting = false;
      notifyListeners();
    }
  }

  static Future<T> _firstOk<T>(List<Future<T>> fs) {
    final c = Completer<T>();
    var left = fs.length;
    Object? last;
    for (final f in fs) {
      f.then(
        (v) {
          if (!c.isCompleted) c.complete(v);
        },
        onError: (Object e) {
          last = e;
          if (--left == 0 && !c.isCompleted) c.completeError(last!);
        },
      );
    }
    return c.future;
  }

  String _linkOf(String h) {
    if (h == '127.0.0.1') return 'USB cable';
    final a = InternetAddress.tryParse(h);
    if (a == null) return 'Internet';
    final b = a.rawAddress;
    if (a.type == InternetAddressType.IPv4) {
      if (b[0] == 100 && b[1] >= 64 && b[1] < 128) return 'VPN';
      if (b[0] == 10 || (b[0] == 172 && b[1] >= 16 && b[1] < 32) || (b[0] == 192 && b[1] == 168)) return 'Wi-Fi';
      return 'Internet';
    }
    return 'Wi-Fi';
  }

  Future<void> _loop() async {
    while (_running) {
      if (!online) {
        if (!await _connect()) {
          _fails++;
          final wait = Duration(seconds: (5 * (1 << (_fails.clamp(1, 4) - 1))).clamp(5, 60));
          final done = Completer<void>();
          _retry = Timer(wait, done.complete);
          await done.future;
          continue;
        }
        _cursor = (status['events'] as num?)?.toInt() ?? 0;
      }
      // Long poll: the other side answers as soon as something happens, or after 25 s.
      try {
        final r = await client!.get('/v1/events', q: {'after': '$_cursor'}, timeout: const Duration(seconds: 40)) as Map;
        final last = (r['last'] as num).toInt();
        if (last < _cursor) _cursor = 0; // it restarted
        for (final e in List<Map>.from(r['events'] ?? const [])) {
          _cursor = (e['seq'] as num).toInt().clamp(_cursor, 1 << 62);
          _onEvent(e);
        }
        _cursor = last > _cursor ? last : _cursor;
      } catch (e) {
        if (e is PeerError && e.status == 401) {
          // It forgot us (unlinked on the other side).
          online = false;
          engine.notifyListeners();
          _running = false;
          return;
        }
        online = false;
        engine.notifyListeners();
        notifyListeners();
      }
    }
  }

  /// Texts that arrived while FluidLink was locked here ("Hold new texts while locked").
  final _held = <Map>[];

  void _release() {
    final h = _held.toList();
    _held.clear();
    h.forEach(_onEvent);
  }

  void _onEvent(Map e) {
    if ((e['type'] == 'sms' || (e['type'] == 'notif' && e['category'] == 'msg')) && engine.lock.holding) {
      _held.add(e);
      if (_held.length > 200) _held.removeAt(0);
      return;
    }
    switch (e['type']) {
      case 'notif':
        notifs.removeWhere((n) => n.key == '${e['key']}');
        final n = RemoteNotif(peer.id, e);
        notifs.insert(0, n);
        engine.onRemoteNotif?.call(this, n);
      case 'notifGone':
        notifs.removeWhere((n) => n.key == '${e['key']}');
      case 'remote':
        peer.remote = e['remote'] as String?;
        unawaited(engine.store.savePeers().catchError((_) {}));
      case 'battery':
        status = {
          ...status,
          'battery': {'level': e['level'], 'charging': e['charging']},
        };
    }
    if (e['type'] == 'screen' || e['type'] == 'screenOffer') engine.onScreen?.call(this, e);
    if (e['type'] == 'pcScreen') engine.onPcScreen?.call(this, e);
    _changes.add(e);
    if (_running) notifyListeners();
    engine.notifyListeners();
  }

  Future<void> _loadNotifs() async {
    if (!can('notifications')) return;
    try {
      final r = await client!.get('/v1/notifs') as Map;
      notifs
        ..clear()
        ..addAll([for (final n in List<Map>.from(r['items'] ?? const [])) RemoteNotif(peer.id, n)]);
      notifs.sort((a, b) => b.when.compareTo(a.when));
      status = {...status, 'notifAccess': r['access']};
      notifyListeners();
      engine.notifyListeners();
    } catch (_) {}
  }

  Future<void> refreshStatus() async {
    try {
      status = await client!.get('/v1/status') as Map;
      notifyListeners();
    } catch (_) {}
  }

  // Shorthands for the screens.
  Future<dynamic> get(String path, [Map<String, String>? q]) {
    final c = client;
    if (c == null || !online) throw PeerError('${peer.name} is offline');
    return c.get(path, q: q, timeout: const Duration(seconds: 30));
  }

  Future<dynamic> post(String path, [Object? body]) {
    final c = client;
    if (c == null || !online) throw PeerError('${peer.name} is offline');
    return c.post(path, body, timeout: const Duration(seconds: 30));
  }

  Uri url(String path, [Map<String, String>? q]) => Uri(scheme: 'https', host: host, port: online ? _livePort : port, path: path, queryParameters: q);

  /// Downloads a file from this device into [dest] (a full path). Returns the path written.
  Future<String> download(String path, Map<String, String> q, String dest, {void Function(int got, int total)? progress}) async {
    final c = client;
    if (c == null || !online) throw PeerError('${peer.name} is offline');
    final rs = await c.download(path, q);
    final part = File('$dest.fluidlink-part');
    await part.parent.create(recursive: true);
    final sink = part.openWrite();
    var got = 0;
    final total = rs.contentLength;
    try {
      await for (final chunk in rs) {
        sink.add(chunk);
        got += chunk.length;
        progress?.call(got, total);
      }
      await sink.close();
    } catch (e) {
      await sink.close();
      await part.delete().catchError((_) => part);
      rethrow;
    }
    final out = await freeName(dest);
    await part.rename(out);
    return out;
  }

  /// Sends a local file to [remotePath] on this device. Returns where it landed.
  Future<String> upload(String localPath, String remotePath, {bool overwrite = false}) async {
    final c = client;
    if (c == null || !online) throw PeerError('${peer.name} is offline');
    final f = File(localPath);
    final st = await f.stat();
    final r = await c.put('/v1/fs/write', {'path': remotePath, if (overwrite) 'overwrite': '1', 'mtime': '${st.modified.millisecondsSinceEpoch}'}, f.openRead(), st.size);
    return '${r['path']}';
  }
}

/// FluidLink itself: this device's identity, finding and linking devices, the server that
/// shares this device, and the connections to every linked device.
class Engine extends ChangeNotifier {
  final store = Store();
  late final lock = AppLock(store);
  late Discovery discovery;
  final server = Server();
  late final gate = RemoteGate(secrets: () => {me.id: _selfSecret, for (final p in store.peers.values) p.id: p.secret}, tlsPort: () => server.remotePort);

  /// Lets this computer test its own away-from-home address from the outside. New every start.
  final _selfSecret = randomId(32);
  late final Host host;
  final Map<String, _PairSession> _pairs = {};
  final Map<String, PeerConn> conns = {};
  final List<DateTime> _pairTimes = [];
  PairPrompt? pairPrompt;
  Invite? invite;

  /// Called when a linked device posts a notification (the app shows it natively).
  void Function(PeerConn c, RemoteNotif n)? onRemoteNotif;

  /// A phone's screen: it offers to share, stopped, or control was switched on or off.
  void Function(PeerConn c, Map e)? onScreen;

  /// A computer's screen: it stopped, or its switches for this device changed.
  void Function(PeerConn c, Map e)? onPcScreen;

  /// Called when a linked device's clipboard changes (the app copies it here).
  void Function(Peer from, ClipItem item)? onClip;

  Identity get me => store.identity;
  Settings get settings => store.settings;
  String kind = 'computer';
  int get port => server.port == 0 ? kPort : server.port;

  /// The gate's port (tests use others, so two devices fit on one machine).
  int gatePort = kRemotePort;

  Future<void> init({String? stateDir, int firstPort = kPort}) async {
    await store.load(override: stateDir);
    await lock.init();
    lock.addListener(() {
      if (!lock.holding) releaseHeld();
      notifyListeners();
    });
    if (Platform.isAndroid) {
      final info = await Native.map('deviceInfo').catchError((_) => {});
      kind = info['tablet'] == true ? 'tablet' : 'phone';
      if (settings.deviceName.isEmpty) settings.deviceName = '${info['name'] ?? info['model'] ?? 'My phone'}';
    } else if (settings.deviceName.isEmpty) {
      settings.deviceName = await _computerName();
    }
    await store.saveSettings();
    host = Host(store, (r) => r.id ?? '');
    server.auth = _auth;
    _mountPairing();
    host.mount(server);
    await host.init();
    await server.start(me.certPem, me.keyPem, firstPort);
    await syncGate();
    host.remoteAddress = () => gate.on ? _sharedAddress : null;
    host.addresses = addresses;
    server.route('GET', '/v1/dial', (r) async => JsonRes({'streams': r.viaTunnel ? await gate.dials(r.id!) : const []}));
    discovery = Discovery(hello: _hello, selfId: me.id)..visible = settings.discoverable;
    discovery.addListener(_onNearby);
    await discovery.start();
    for (final peer in store.peers.values) {
      _conn(peer).start();
    }
    addListener(_updateService);
    _updateService();
  }

  String? _serviceText;

  /// On Android, the ongoing notification keeps FluidLink reachable while devices are linked.
  void _updateService() {
    if (!Platform.isAndroid) return;
    if (store.peers.isEmpty) {
      if (_serviceText != null) unawaited(Native.call('stopService').catchError((_) => null));
      _serviceText = null;
      return;
    }
    final on = conns.values.where((c) => c.online).map((c) => c.peer.name).toList();
    final text = on.isEmpty ? 'Ready for your computers' : 'Connected to ${on.join(', ')}';
    if (text == _serviceText) return;
    _serviceText = text;
    unawaited(Native.call('startService', {'text': text}).catchError((_) => null));
  }

  Future<String> _computerName() async {
    try {
      if (Platform.isMacOS) {
        final r = await Process.run('scutil', ['--get', 'ComputerName']);
        final s = '${r.stdout}'.trim();
        if (s.isNotEmpty) return s;
      }
    } catch (_) {}
    final h = Platform.localHostname.split('.').first;
    return h.isEmpty ? 'My computer' : h;
  }

  Map<String, dynamic> _hello() => {'fl': 1, 'id': me.id, 'name': settings.deviceName, 'kind': kind, 'os': osName, 'port': port, 'fp': me.fingerprint, 'v': kVersion};

  PeerConn _conn(Peer peer) => conns.putIfAbsent(peer.id, () => PeerConn(this, peer));

  List<PeerConn> get linked {
    final l = [for (final p in store.peers.values) _conn(p)];
    l.sort((a, b) => a.online != b.online ? (a.online ? -1 : 1) : a.peer.name.toLowerCase().compareTo(b.peer.name.toLowerCase()));
    return l;
  }

  PeerConn? get selected {
    final id = settings.selectedPeer;
    if (id != null && store.peers[id] != null) return _conn(store.peers[id]!);
    final l = linked;
    return l.isEmpty ? null : l.first;
  }

  void select(String id) {
    settings.selectedPeer = id;
    unawaited(store.saveSettings().catchError((_) {}));
    notifyListeners();
  }

  /// Devices nearby that aren't linked yet.
  List<Nearby> get unlinkedNearby => discovery.devices.values.where((d) => !store.peers.containsKey(d.id)).toList();

  void _onNearby() {
    for (final d in discovery.devices.values) {
      final c = conns[d.id];
      if (c != null && !c.online) c.poke();
      if (c != null && c.remote) unawaited(c._tryBetter());
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------- auth

  String? _auth(Req r) {
    final id = r.id, key = r.key;
    final peer = id == null ? null : store.peers[id];
    if (peer == null || key == null || !sameSecret(key, peer.secret)) {
      return r.viaTunnel && id == me.id && key != null && r.path == '/v1/status' && sameSecret(key, _selfSecret) ? me.id : null;
    }
    peer.lastSeen = DateTime.now();
    return peer.id;
  }

  // ---------------------------------------------------------------- pairing (this side asks)

  /// Links with a device found nearby, scanned from a QR code or typed in. Both screens then
  /// show the same six digits; [code] is the one-time code from a QR code or typed address.
  PairAttempt pair({required String host, required int port, String? fingerprint, String? code, String name = 'the other device', String kind = 'computer'}) {
    final a = PairAttempt(name, kind);
    () async {
      final c = PeerClient(host: host, port: port, expectFingerprint: fingerprint, selfId: me.id);
      try {
        final info = await c.get('/v1/info') as Map;
        final theirFp = c.seenFingerprint!;
        // An existing link stays as it is until the new one is approved.
        a.name = '${info['name'] ?? a.name}';
        a.kind = '${info['kind'] ?? a.kind}';
        a.notifyListeners();
        final nonce = randomId(), secret = randomId(32);
        final start = await c.post('/v1/pair/start', {..._hello(), 'commit': commitOf(nonce), 'invite': ?code}) as Map;
        a.code = pairCode(me.fingerprint, theirFp, nonce, start['nonce']);
        await c.post('/v1/pair/reveal', {'pairId': start['pairId'], 'nonce': nonce, 'secret': secret});
        a.set('waiting');
        final until = DateTime.now().add(const Duration(minutes: 3));
        while (DateTime.now().isBefore(until) && a.status == 'waiting') {
          final w = await c.get('/v1/pair/wait', q: {'pairId': start['pairId']}, timeout: const Duration(seconds: 40)) as Map;
          if (w['status'] == 'approved') {
            final peer = Peer(
              id: info['id'],
              name: '${info['name']}',
              kind: '${info['kind']}',
              os: '${info['os']}',
              fingerprint: theirFp,
              secret: secret,
              port: (info['port'] as num?)?.toInt() ?? port,
              addresses: [host],
              lastSeen: DateTime.now(),
              approvedBy: '${info['name']}',
              linkedAt: DateTime.now(),
            );
            await _addPeer(peer, chosen: false);
            a.peer = peer;
            a.set('approved');
            return;
          }
          if (w['status'] == 'declined') {
            a.set('declined');
            return;
          }
        }
        if (a.status == 'waiting') a.set('failed', 'No answer from ${a.name}.');
      } catch (e) {
        a.set('failed', e is PeerError ? e.message : 'Couldn’t reach that device. Check the address, and that FluidLink is open on it.');
      } finally {
        c.close();
      }
    }();
    return a;
  }

  /// [chosen] is false where nobody was asked what the new device may use.
  Future<void> _addPeer(Peer peer, {bool chosen = true}) async {
    peer.ownName ??= peer.name;
    final old = store.peers[peer.id];
    // The very same key linking again is the same device: it keeps its name and settings here.
    if (old != null && old.fingerprint == peer.fingerprint) {
      final perms = peer.perms;
      _inherit(peer, old);
      if (chosen) peer.perms = perms..mutedApps = {...perms.mutedApps, ...old.perms.mutedApps};
    }
    store.peers[peer.id] = peer;
    await store.savePeers();
    settings.selectedPeer ??= peer.id;
    settings.onboarded = true;
    await store.saveSettings();
    conns.remove(peer.id)?.stop();
    _conn(peer).start();
    notifyListeners();
  }

  /// Makes a new one-time code for the QR code and the typed address (10 minutes, once).
  Invite newInvite() {
    final n = randomId(4);
    final digits = (int.parse(n, radix: 16) % 100000000).toString().padLeft(8, '0');
    invite = Invite('${digits.substring(0, 4)}-${digits.substring(4)}', DateTime.now().add(const Duration(minutes: 10)));
    notifyListeners();
    return invite!;
  }

  Future<List<String>> vpnAddresses() async {
    final out = <String>[];
    try {
      for (final ni in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
        final vpn = RegExp(r'^(tailscale|wg|zt|tun|utun|ts)|wireguard|zerotier|tailscale', caseSensitive: false).hasMatch(ni.name);
        for (final a in ni.addresses) {
          if (vpn || (a.rawAddress[0] == 100 && a.rawAddress[1] >= 64 && a.rawAddress[1] < 128)) out.add(a.address);
        }
      }
    } catch (_) {}
    return out;
  }

  /// This device's addresses others can reach (private networks and VPNs first).
  Future<List<String>> addresses() async {
    final out = <String>[];
    try {
      for (final ni in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
        // Networks that exist only inside this computer (containers, virtual machines).
        if (RegExp(r'^(docker|br-|veth|virbr|lxc|podman|cni|vmnet|vboxnet)|vEthernet|VirtualBox|VMware', caseSensitive: false).hasMatch(ni.name)) continue;
        for (final a in ni.addresses) {
          if (a.isLoopback || a.rawAddress[0] == 169) continue;
          out.add(a.address);
        }
      }
    } catch (_) {}
    int rank(String a) => a.startsWith('192.168.') || a.startsWith('10.') || a.startsWith('172.')
        ? 0
        : a.startsWith('100.')
        ? 1
        : 2;
    out.sort((a, b) => rank(a).compareTo(rank(b)));
    return out;
  }

  /// The link in the QR code: `fluidlink://pair?h=…&p=…&fp=…&c=…&n=…`.
  Future<String> pairLink() async {
    final inv = invite != null && invite!.valid ? invite! : newInvite();
    final addrs = await addresses();
    return Uri(scheme: 'fluidlink', host: 'pair', queryParameters: {'h': addrs.join(','), 'p': '$port', 'fp': me.fingerprint, 'c': inv.code, 'n': settings.deviceName}).toString();
  }

  void _mountPairing() {
    server.open('GET', '/v1/info', (r) async => JsonRes({..._hello(), 'version': kVersion}));
    server.open('POST', '/v1/pair/start', (r) async {
      final b = await r.json();
      final now = DateTime.now();
      _pairTimes.removeWhere((t) => now.difference(t) > const Duration(minutes: 1));
      if (_pairTimes.length >= 10) throw HttpError(429, 'Too many tries. Wait a minute.');
      _pairTimes.add(now);
      if (!settings.discoverable && !_inviteOk(b['invite'])) throw HttpError(403, 'Linking is turned off on this device');
      _pairs.removeWhere((_, s) => now.difference(s.started) > const Duration(minutes: 5));
      if (_pairs.length > 20) throw HttpError(429, 'Too many tries. Wait a minute.');
      final s = _PairSession(randomId(), b, randomId(), r.remote);
      _pairs[s.id] = s;
      return JsonRes({'pairId': s.id, 'nonce': s.nonce});
    });
    server.open('POST', '/v1/pair/reveal', (r) async => _reveal(await r.json()));
    server.open('GET', '/v1/pair/wait', (r) async {
      final s = _pairs[r.q['pairId']];
      if (s == null) return const JsonRes({'status': 'declined'});
      await Future.any([s.decided.future, Future.delayed(const Duration(seconds: 25))]);
      if (s.status != 'pending') _pairs.remove(s.id);
      return JsonRes({'status': s.status});
    });
    server.route('POST', '/v1/unlink', (r) async {
      final id = r.id!;
      store.peers.remove(id);
      host.screen.forget(id);
      host.pc.forget(id);
      conns.remove(id)?.stop();
      gate.cut(id);
      await store.savePeers();
      notifyListeners();
      return const JsonRes({'ok': true});
    });
  }

  bool _inviteOk(Object? code) {
    final inv = invite;
    if (inv == null || !inv.valid || code is! String) return false;
    return sameSecret(code.replaceAll(RegExp(r'[^0-9]'), ''), inv.code.replaceAll('-', ''));
  }

  Future<JsonRes> _reveal(Map b) async {
    final s = _pairs[b['pairId']];
    if (s == null || s.code != null || commitOf('${b['nonce']}') != s.req['commit']) return const JsonRes({'error': 'Linking failed'}, 400);
    s.code = pairCode(me.fingerprint, '${s.req['fp']}', '${b['nonce']}', s.nonce);
    // A valid one-time code (from the QR code or typed address) still shows the digits, so
    // the person can see which device is linking, but is used up by this attempt.
    if (_inviteOk(s.req['invite'])) invite = null;
    final prompt = PairPrompt(s.id, '${s.req['name']}', '${s.req['kind']}', s.code!, from: '${s.req['id']}');
    pairPrompt = prompt;
    notifyListeners();
    prompt.answer.future.timeout(const Duration(minutes: 3), onTimeout: () => false).then((yes) async {
      if (pairPrompt == prompt) pairPrompt = null;
      if (yes) {
        final r = s.req;
        await _addPeer(
          Peer(
            id: '${r['id']}',
            name: '${r['name']}',
            kind: '${r['kind']}',
            os: '${r['os']}',
            fingerprint: '${r['fp']}',
            secret: '${b['secret']}',
            port: (r['port'] as num?)?.toInt() ?? kPort,
            addresses: [if (s.remote.isNotEmpty) s.remote],
            lastSeen: DateTime.now(),
            perms: prompt.perms,
            approvedBy: settings.deviceName,
            linkedAt: DateTime.now(),
          ),
        );
      }
      s.status = yes ? 'approved' : 'declined';
      if (!s.decided.isCompleted) s.decided.complete();
      notifyListeners();
    });
    return const JsonRes({'ok': true});
  }

  // ---------------------------------------------------------------- linked devices

  Future<void> unlink(Peer peer) async {
    final c = conns.remove(peer.id);
    // Cut it off here first; telling the other side can wait or fail.
    store.peers.remove(peer.id);
    host.screen.forget(peer.id);
    host.pc.forget(peer.id);
    gate.cut(peer.id);
    try {
      if (c != null && c.online) await c.client!.post('/v1/unlink', null, timeout: const Duration(seconds: 5));
    } catch (_) {}
    c?.stop();
    if (settings.selectedPeer == peer.id) settings.selectedPeer = null;
    await store.savePeers();
    await store.saveSettings();
    notifyListeners();
  }

  /// Gives [peer] the name and settings of [old]. What it may use never gets wider by this.
  void _inherit(Peer peer, Peer old) {
    final a = peer.perms, b = old.perms;
    peer
      ..name = old.name
      ..clipMode = old.clipMode
      ..adbSerial ??= old.adbSerial
      ..model ??= old.model
      ..notSame.addAll(old.notSame)
      ..perms = Perms(
        photos: a.photos && b.photos,
        files: a.files && b.files,
        notifications: a.notifications && b.notifications,
        messages: a.messages && b.messages,
        clipboard: a.clipboard && b.clipboard,
        tools: a.tools && b.tools,
        screen: a.screen && b.screen,
        control: a.control && b.control,
        askFirst: a.askFirst || b.askFirst,
        mutedApps: {...a.mutedApps, ...b.mutedApps},
      );
  }

  /// An older entry that is probably [peer] too, linked before a reinstall or reset: the same kind
  /// of device with the same model or name, and not connected while [peer] is. Only a reason to ask
  /// the person; it grants nothing.
  Peer? lookalike(Peer peer) {
    if (conns[peer.id]?.online != true) return null;
    String norm(String? s) => (s ?? '').trim().toLowerCase();
    for (final o in store.peers.values) {
      if (o.id == peer.id || conns[o.id]?.online == true || o.kind != peer.kind || norm(o.os) != norm(peer.os)) continue;
      if (peer.notSame.contains(o.id) || o.notSame.contains(peer.id)) continue;
      final m = norm(o.model), n = norm(peer.model);
      if (m.isNotEmpty && n.isNotEmpty) {
        if (m == n) return o;
        continue;
      }
      final names = {norm(o.name), norm(o.ownName)}..remove('');
      if (names.contains(norm(peer.name)) || names.contains(norm(peer.ownName))) return o;
    }
    return null;
  }

  /// "Yes, the same device": one entry with the old one's name and settings. The old key stops
  /// working; [peer] stays trusted by its own key, from its own linking.
  Future<void> joinSame(Peer peer, Peer old) async {
    if (store.peers[peer.id] != peer || store.peers[old.id] != old) return;
    _inherit(peer, old);
    List<String> moved(List<String> l) => [for (final k in l) k.startsWith('${old.id}/') ? '${peer.id}/${k.substring(old.id.length + 1)}' : k];
    settings
      ..pinnedApps = moved(settings.pinnedApps).toSet().toList()
      ..recentApps = moved(settings.recentApps).toSet().toList();
    if (settings.selectedPeer == old.id) settings.selectedPeer = peer.id;
    await unlink(old);
  }

  /// "No, another one": both stay, and FluidLink doesn't ask again.
  Future<void> keepBoth(Peer peer, Peer old) async {
    peer.notSame.add(old.id);
    await store.savePeers();
    notifyListeners();
  }

  Future<void> rename(Peer peer, String name) async {
    peer.name = name.trim().isEmpty ? peer.name : name.trim();
    await store.savePeers();
    notifyListeners();
  }

  /// What [peer] may do with this device's screen changed here: it counts at once.
  Future<void> screenPerms(Peer peer) async {
    if (Platform.isAndroid) {
      host.screen.permsChanged(peer.id);
    } else {
      host.pc.permsChanged(peer.id);
    }
    await savePerms();
  }

  Future<void> savePerms() async {
    await store.savePeers();
    notifyListeners();
  }

  /// Tries every way to reach [c] and reports each part. A way counts only after the other side
  /// proved the certificate saved when you linked.
  Stream<TestRow> test(PeerConn c) async* {
    final direct = c._candidates();
    var proved = false, approved = false, refused = false, wrong = false;
    Future<TestRow> tryAll(String name, Iterable<String> hosts, String none) async {
      if (hosts.isEmpty) return TestRow(name, null, none);
      for (final h in hosts) {
        final (ok, ms, err) = await c._probe(h, null);
        proved |= ok || err == 'refused';
        approved |= ok;
        refused |= err == 'refused';
        wrong |= err == 'wrong';
        if (ok) return TestRow(name, true, 'Reached in $ms ms', route: true);
      }
      return TestRow(name, null, wrong ? 'Another computer answered, so FluidLink stopped' : 'Not reachable that way right now');
    }

    yield await tryAll('Home network', direct.where((h) => c._linkOf(h) == 'Wi-Fi' || c._linkOf(h) == 'USB cable'), 'Not at home right now');
    yield await tryAll('VPN', direct.where((h) => c._linkOf(h) == 'VPN'), 'Not set up');
    final knows = c.peer.remote != null || gate.reachable(c.peer.id);
    if (settings.noPublic) {
      yield const TestRow('Away-from-home address', null, 'Turned off in Security');
    } else if (!knows) {
      yield* Stream.fromFuture(tryAll('Public address', direct.where((h) => c._linkOf(h) == 'Internet'), 'Away-from-home address not set up'));
    } else {
      final (ok, ms, err) = await c._probe(null, c._relayTo);
      proved |= ok || err == 'refused';
      approved |= ok;
      wrong |= err == 'wrong';
      yield TestRow('Away-from-home address', ok, ok ? 'Reached in $ms ms' : 'No answer. The tunnel may be off, or its provider blocked it.', route: true);
    }
    yield TestRow(
      'This is ${c.peer.name}',
      wrong && !proved ? false : (proved ? true : null),
      wrong && !proved ? 'Another computer answered at its address. Nothing was sent.' : (proved ? 'Its key matches the one saved when you linked' : 'Couldn’t check yet'),
    );
    yield TestRow('This device is approved', approved ? true : (refused ? false : null), approved ? 'Yes' : (refused ? 'No. It was removed there. Link it again.' : 'Couldn’t check yet'));
    yield TestRow('Encryption', proved ? true : null, proved ? 'Locked between your two devices' : 'Couldn’t check yet');
    if (approved && !c.online) c.poke();
    for (var i = 0; approved && !c.online && i < 30; i++) {
      await Future.delayed(const Duration(milliseconds: 100));
    }
    yield TestRow('Sync', c.online ? true : (approved ? false : null), c.online ? 'Up to date' : (approved ? 'Connecting is taking longer than it should' : 'Waits until they’re connected'));
  }

  // ---------------------------------------------------------------- lock

  /// Hands over the texts that waited for an unlock.
  void releaseHeld() {
    for (final c in conns.values) {
      c._release();
    }
  }

  /// "Forgot your PIN?": every link goes, then the PIN.
  Future<void> forgetPin() => lock.forget(() async {
    for (final p in store.peers.values.toList()) {
      await unlink(p);
    }
  });

  // ---------------------------------------------------------------- away from home

  static Uri? _url(String s) => remoteUrlOf(s);

  /// Opens the door for the tunnel, so the address can be checked before it's saved.
  Future<String?> openGate() async {
    await gate.start(port: gatePort);
    return gate.error;
  }

  /// Tries [address] the way a device that is out would: through the tunnel, back to this
  /// computer, checking its own certificate at the end. Returns null, or what's wrong.
  Future<String?> checkAddress(String address) async {
    final u = _url(address);
    if (u == null) return 'A web address starts with https://';
    final err = await openGate();
    if (err != null) return err;
    Relay? relay;
    PeerClient? c;
    try {
      final probe = await probeAddress(u, _selfSecret);
      if (probe != null) return probe;
      relay = await Relay.out(u, _selfSecret);
      c = PeerClient(host: '127.0.0.1', port: relay.port, expectFingerprint: me.fingerprint, selfId: me.id, secret: _selfSecret);
      await c.get('/v1/status', timeout: const Duration(seconds: 20));
      return null;
    } catch (_) {
      return c?.seenFingerprint != null && c!.seenFingerprint != me.fingerprint
          ? 'That address opens a different computer.'
          : 'Something answered at that address, but it didn’t reach FluidLink on this computer.';
    } finally {
      c?.close();
      relay?.close();
    }
  }

  String? get _sharedAddress => settings.remoteAddress.isEmpty || settings.noPublic ? null : settings.remoteAddress;

  /// The tunnel's door is open only while an address is set up and allowed.
  Future<void> syncGate() => _sharedAddress == null ? gate.stop() : gate.start(port: gatePort);

  /// "Never use a public address": drops a connection that uses one right away.
  void setNoPublic(bool on) {
    settings.noPublic = on;
    unawaited(syncGate());
    host.events.add('remote', {'remote': on ? null : _sharedAddress});
    for (final c in conns.values) {
      if (on && c.online && (c.remote || c.link == 'Internet')) c.drop();
      c.poke();
    }
  }

  /// Saves how this device connects away from home and tells the linked devices.
  Future<void> setRemote(String method, String address) async {
    settings.remoteMethod = method;
    settings.remoteAddress = address.isEmpty ? '' : _url(address).toString();
    await syncGate();
    await store.saveSettings();
    host.events.add('remote', {'remote': host.remoteAddress?.call()});
    notifyListeners();
  }

  // ---------------------------------------------------------------- clipboard

  final clipRules = ClipRules();

  /// Recent clipboard items (both ways), only when "Keep recent items" is on.
  final List<ClipItem> clipHistory = [];

  void _remember(ClipItem item) {
    if (!settings.clipHistory) return;
    clipHistory.removeWhere((i) => i.hash == item.hash);
    clipHistory.insert(0, item);
    if (clipHistory.length > 10) clipHistory.removeRange(10, clipHistory.length);
  }

  ClipMode clipModeOf(Peer p) => ClipMode.parse(p.clipMode);

  Future<void> setClipMode(Peer p, ClipMode m) async {
    p.clipMode = m.name;
    await store.savePeers();
    notifyListeners();
  }

  /// Any linked device gets automatic copies from this one (so the clipboard needs watching).
  bool get clipWatched => settings.shareClipboard && store.peers.values.any((p) => clipModeOf(p).sends);

  /// This device's clipboard changed: send it to every linked device set to get it (one to all).
  /// [secret] copies (marked by a password manager) never leave the device.
  void localClip(ClipItem item, {bool secret = false}) {
    if (secret || !settings.shareClipboard) return;
    if (!clipRules.takeLocal(item)) return;
    _remember(item);
    for (final c in conns.values) {
      if (c.online && clipModeOf(c.peer).sends && c.can('clipboard')) {
        unawaited(c.post('/v1/clip', item.toJson(auto: true)).catchError((_) {}));
      }
    }
  }

  /// "Send clipboard to …": one device, on purpose, whatever its mode.
  Future<void> sendClip(PeerConn c, ClipItem item) async {
    if (item.isEmpty) throw PeerError('The clipboard is empty');
    clipRules.takeLocal(item);
    _remember(item);
    await c.post('/v1/clip', item.toJson());
  }

  /// "Send clipboard" from the phone's notification, tile or share sheet: to the linked devices
  /// that take its copies, or to every one online when none is set to.
  Future<int> sendClipEverywhere(ClipItem item) async {
    final online = conns.values.where((c) => c.online && c.can('clipboard')).toList();
    final chosen = online.where((c) => clipModeOf(c.peer).sends).toList();
    var n = 0;
    for (final c in chosen.isEmpty ? online : chosen) {
      try {
        await sendClip(c, item);
        n++;
      } catch (_) {}
    }
    return n;
  }

  /// A copy arrived from [peer]. Returns whether it was applied here.
  bool remoteClip(Peer peer, ClipItem item, {required bool auto}) {
    if (!clipRules.takeRemote(item, auto: auto, mode: clipModeOf(peer), syncOn: settings.shareClipboard)) return false;
    _remember(item);
    onClip?.call(peer, item);
    return true;
  }

  /// Every notification from every linked device, newest first.
  List<RemoteNotif> get allNotifs {
    final l = [for (final c in conns.values) ...c.notifs];
    l.sort((a, b) => b.when.compareTo(a.when));
    return l;
  }

  /// Where "Save to computer" puts things.
  String get saveFolder => settings.saveFolder ?? p.join(homeDir, Platform.isWindows ? 'Pictures' : 'Pictures', 'FluidLink');

  Future<void> setDiscoverable(bool on) async {
    settings.discoverable = on;
    discovery.visible = on;
    await store.saveSettings();
    notifyListeners();
  }

  Future<void> save() async {
    await store.saveSettings();
    notifyListeners();
  }

  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    discovery.goodbye();
    discovery.dispose();
    for (final c in conns.values) {
      c.stop();
    }
    unawaited(server.stop());
    unawaited(gate.stop());
    super.dispose();
  }

  /// Copyable details for bug reports, without names, addresses or keys.
  String diagnostics() => const JsonEncoder.withIndent('  ').convert({
    'version': kVersion,
    'os': '$osName ${Platform.operatingSystemVersion}',
    'kind': kind,
    'linked': store.peers.length,
    'online': conns.values.where((c) => c.online).length,
    'server': server.port == 0 ? 'not listening: ${server.error}' : 'listening',
    'discoverable': settings.discoverable,
  });
}
