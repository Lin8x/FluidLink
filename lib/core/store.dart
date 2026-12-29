import 'dart:convert';
import 'dart:io';

import 'package:basic_utils/basic_utils.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'util.dart';

/// This device: a random id and a self-signed TLS certificate. Other devices pin the
/// certificate's SHA-256 once the 6-digit code has been checked.
class Identity {
  final String id;
  final String certPem;
  final String keyPem;
  late final String fingerprint = sha256.convert(CryptoUtils.getBytesFromPEMString(certPem)).toString();

  Identity(this.id, this.certPem, this.keyPem);

  static Identity create() {
    final kp = CryptoUtils.generateEcKeyPair(curve: 'prime256v1');
    final priv = kp.privateKey as ECPrivateKey, pub = kp.publicKey as ECPublicKey;
    final csr = X509Utils.generateEccCsrPem({'CN': 'FluidLink'}, priv, pub);
    final cert = X509Utils.generateSelfSignedCertificate(priv, csr, 36500);
    return Identity(randomId(), cert, CryptoUtils.encodeEcPrivateKeyToPem(priv));
  }

  Map<String, dynamic> toJson() => {'id': id, 'cert': certPem, 'key': keyPem};
  static Identity fromJson(Map j) => Identity(j['id'], j['cert'], j['key']);
}

/// What a linked device may use on this one. Asked on the phone, per computer.
class Perms {
  bool photos, files, notifications, messages, clipboard, tools;

  /// This device's screen: whether the other one may see it, may tap and type, and (computers)
  /// whether someone here has to allow it first.
  bool screen, control, askFirst;
  Set<String> mutedApps; // notification packages that are never sent

  Perms({
    this.photos = true,
    this.files = true,
    this.notifications = true,
    this.messages = true,
    this.clipboard = true,
    this.tools = true,
    this.screen = true,
    this.control = true,
    this.askFirst = true,
    Set<String>? mutedApps,
  }) : mutedApps = mutedApps ?? {};

  bool allows(String cap) => switch (cap) {
    'photos' => photos,
    'files' => files,
    'notifications' => notifications,
    'messages' => messages,
    'clipboard' => clipboard,
    'tools' => tools,
    'screen' => screen,
    'control' => control,
    _ => true,
  };

  void set(String cap, bool on) {
    switch (cap) {
      case 'photos':
        photos = on;
      case 'files':
        files = on;
      case 'notifications':
        notifications = on;
      case 'messages':
        messages = on;
      case 'clipboard':
        clipboard = on;
      case 'tools':
        tools = on;
      case 'screen':
        screen = on;
      case 'control':
        control = on;
      case 'askFirst':
        askFirst = on;
    }
  }

  Map<String, dynamic> toJson() => {
    'photos': photos,
    'files': files,
    'notifications': notifications,
    'messages': messages,
    'clipboard': clipboard,
    'tools': tools,
    'screen': screen,
    'control': control,
    'askFirst': askFirst,
    'muted': mutedApps.toList(),
  };
  static Perms fromJson(Map? j) => j == null
      ? Perms()
      : Perms(
          photos: j['photos'] ?? true,
          files: j['files'] ?? true,
          notifications: j['notifications'] ?? true,
          messages: j['messages'] ?? true,
          clipboard: j['clipboard'] ?? true,
          tools: j['tools'] ?? true,
          screen: j['screen'] ?? true,
          control: j['control'] ?? true,
          askFirst: j['askFirst'] ?? true,
          mutedApps: Set<String>.from(j['muted'] ?? const []),
        );
}

/// A device this one has checked a code with. Both sides keep the same shared key.
class Peer {
  String id;
  String name;
  String kind; // phone | tablet | computer | tv
  String os;
  String fingerprint;
  String secret;
  int port;
  List<String> addresses;
  DateTime? lastSeen;
  Perms perms; // what this peer may use here
  String? model; // Android model, used to find it over adb
  String? adbSerial; // last adb serial that matched it
  String? remote; // where it can be reached from anywhere (https://…), when it is a meeting point
  String? approvedBy; // the device this link was approved on
  DateTime? linkedAt;
  String clipMode; // how this device shares its clipboard with this one (ClipMode name)
  String? ownName; // what it calls itself; [name] may have been changed here
  Set<String> notSame; // look-alikes the person said are other devices

  Peer({
    required this.id,
    required this.name,
    required this.kind,
    required this.os,
    required this.fingerprint,
    required this.secret,
    this.port = 47830,
    List<String>? addresses,
    this.lastSeen,
    Perms? perms,
    this.model,
    this.adbSerial,
    this.clipMode = 'off',
    this.remote,
    this.approvedBy,
    this.linkedAt,
    this.ownName,
    Set<String>? notSame,
  }) : addresses = addresses ?? [],
       notSame = notSame ?? {},
       perms = perms ?? Perms();

  bool get phoneLike => kind == 'phone' || kind == 'tablet';

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'kind': kind,
    'os': os,
    'fp': fingerprint,
    'secret': secret,
    'port': port,
    'addresses': addresses,
    'lastSeen': lastSeen?.toIso8601String(),
    'perms': perms.toJson(),
    'model': model,
    'adb': adbSerial,
    'clip': clipMode,
    'remote': remote,
    'approvedBy': approvedBy,
    'linkedAt': linkedAt?.toIso8601String(),
    'ownName': ownName,
    'notSame': notSame.toList(),
  };
  static Peer fromJson(Map j) => Peer(
    id: j['id'],
    name: j['name'],
    kind: j['kind'] ?? 'computer',
    os: j['os'] ?? '',
    fingerprint: j['fp'],
    secret: j['secret'],
    port: j['port'] ?? 47830,
    addresses: List<String>.from(j['addresses'] ?? const []),
    lastSeen: j['lastSeen'] == null ? null : DateTime.tryParse(j['lastSeen']),
    perms: Perms.fromJson(j['perms']),
    model: j['model'],
    adbSerial: j['adb'],
    clipMode: j['clip'] ?? 'off',
    remote: j['remote'],
    approvedBy: j['approvedBy'],
    linkedAt: j['linkedAt'] == null ? null : DateTime.tryParse(j['linkedAt']),
    ownName: j['ownName'],
    notSame: Set<String>.from(j['notSame'] ?? const []),
  );
}

class ThemeSettings {
  String wall; // black | dark | light | system
  String preset;
  int primary;
  int second;
  int corners;
  int textScale;
  bool calm;

  ThemeSettings({this.wall = 'black', this.preset = 'fluid', this.primary = 0xFF0A84FF, this.second = 0xFF64D2FF, this.corners = 2, this.textScale = 100, this.calm = false});

  Map<String, dynamic> toJson() => {'wall': wall, 'preset': preset, 'p': primary, 'aq': second, 'corners': corners, 'text': textScale, 'calm': calm};
  static ThemeSettings fromJson(Map j) => ThemeSettings(
    wall: j['wall'] ?? 'black',
    preset: j['preset'] ?? 'fluid',
    primary: j['p'] ?? 0xFF0A84FF,
    second: j['aq'] ?? 0xFF64D2FF,
    corners: j['corners'] ?? 2,
    textScale: j['text'] ?? 100,
    calm: j['calm'] ?? false,
  );
}

class Settings {
  String deviceName = '';
  bool onboarded = false;
  bool discoverable = true;
  ThemeSettings theme = ThemeSettings();

  // Updates
  bool checkUpdates = true;
  String updateEvery = 'daily'; // daily | weekly | manual
  bool autoDownload = false;
  bool beta = false;
  DateTime? lastUpdateCheck;

  // Photos and files
  String editor = 'ask'; // ask | system | <command or app path>
  String? saveFolder; // where "Save to computer" puts things
  bool editsAsCopy = true; // edits are saved back as a new version, the original kept

  // Sharing from this device
  bool shareClipboard = true; // the global "Sync clipboard" switch
  int clipExpire = 120; // seconds an automatically synced copy stays on this clipboard; 0 = until replaced
  bool clipHistory = false; // keep the last few clipboard items in Tools
  bool mirrorNotifications = true;

  // Screen
  String quality = 'auto'; // auto | sharp | smooth | saver
  bool screenOffWhileMirroring = false;
  bool keepAwake = true;
  String screenToken = ''; // Wayland: the desktop's own "remember this" for sharing the screen

  // Apps
  List<String> pinnedApps = []; // "peerId/package"
  List<String> recentApps = [];

  String? selectedPeer;

  // Connections and security
  String remoteMethod = ''; // '' (not set up) | home | vpn | cf | cfhand | self | other | proxy
  String remoteAddress = ''; // this computer's address away from home, https://…
  bool noPublic = false; // "Never use a public address"
  int lockAfter = 5; // minutes away before FluidLink asks for the PIN again
  bool holdTexts = true; // "Hold new texts while locked"

  /// Linux AppImage: keep FluidLink in the app menu (with its icon).
  bool appMenu = true;

  /// FluidLink opened its port in this computer's firewall (Allow through firewall).
  bool firewallOpened = false;

  Map<String, dynamic> toJson() => {
    'deviceName': deviceName,
    'onboarded': onboarded,
    'discoverable': discoverable,
    'theme': theme.toJson(),
    'checkUpdates': checkUpdates,
    'updateEvery': updateEvery,
    'autoDownload': autoDownload,
    'beta': beta,
    'lastUpdateCheck': lastUpdateCheck?.toIso8601String(),
    'editor': editor,
    'saveFolder': saveFolder,
    'editsAsCopy': editsAsCopy,
    'shareClipboard': shareClipboard,
    'clipExpire': clipExpire,
    'clipHistory': clipHistory,
    'mirrorNotifications': mirrorNotifications,
    'quality': quality,
    'screenOff': screenOffWhileMirroring,
    'keepAwake': keepAwake,
    'screenToken': screenToken,
    'pinned': pinnedApps,
    'recent': recentApps,
    'selected': selectedPeer,
    'remoteMethod': remoteMethod,
    'remoteAddress': remoteAddress,
    'noPublic': noPublic,
    'lockAfter': lockAfter,
    'holdTexts': holdTexts,
    'appMenu': appMenu,
    'firewallOpened': firewallOpened,
  };

  static Settings fromJson(Map j) {
    final s = Settings();
    s.deviceName = j['deviceName'] ?? '';
    s.onboarded = j['onboarded'] ?? false;
    s.discoverable = j['discoverable'] ?? true;
    s.theme = ThemeSettings.fromJson(j['theme'] ?? const {});
    s.checkUpdates = j['checkUpdates'] ?? true;
    s.updateEvery = j['updateEvery'] ?? 'daily';
    s.autoDownload = j['autoDownload'] ?? false;
    s.beta = j['beta'] ?? false;
    s.lastUpdateCheck = j['lastUpdateCheck'] == null ? null : DateTime.tryParse(j['lastUpdateCheck']);
    s.editor = j['editor'] ?? 'ask';
    s.saveFolder = j['saveFolder'];
    s.editsAsCopy = j['editsAsCopy'] ?? true;
    s.shareClipboard = j['shareClipboard'] ?? true;
    s.clipExpire = j['clipExpire'] ?? 120;
    s.clipHistory = j['clipHistory'] ?? false;
    s.mirrorNotifications = j['mirrorNotifications'] ?? true;
    s.quality = j['quality'] ?? 'auto';
    s.screenOffWhileMirroring = j['screenOff'] ?? false;
    s.keepAwake = j['keepAwake'] ?? true;
    s.screenToken = j['screenToken'] ?? '';
    s.pinnedApps = List<String>.from(j['pinned'] ?? const []);
    s.recentApps = List<String>.from(j['recent'] ?? const []);
    s.selectedPeer = j['selected'];
    s.remoteMethod = j['remoteMethod'] ?? '';
    s.remoteAddress = j['remoteAddress'] ?? '';
    s.noPublic = j['noPublic'] ?? false;
    s.lockAfter = j['lockAfter'] ?? 5;
    s.holdTexts = j['holdTexts'] ?? true;
    s.appMenu = j['appMenu'] ?? true;
    s.firewallOpened = j['firewallOpened'] ?? false;
    return s;
  }
}

/// Everything FluidLink keeps on disk, as small JSON files in the app's own folder, readable
/// only by this user.
class Store {
  late final Directory dir;
  late Identity identity;
  late Settings settings;
  final Map<String, Peer> peers = {};

  /// [override] puts the state somewhere else (used by tests).
  Future<void> load({String? override}) async {
    dir = Directory(override ?? p.join((await getApplicationSupportDirectory()).path, 'state'));
    await dir.create(recursive: true);
    final idFile = File(p.join(dir.path, 'identity.json'));
    if (await idFile.exists()) {
      identity = Identity.fromJson(jsonDecode(await idFile.readAsString()));
    } else {
      identity = Identity.create();
      await _writePrivate(idFile, jsonEncode(identity.toJson()));
    }
    settings = Settings.fromJson(await _read('settings.json') ?? const {});
    for (final j in (await _read('peers.json') as List? ?? const [])) {
      final peer = Peer.fromJson(j);
      peers[peer.id] = peer;
    }
  }

  Future<dynamic> _read(String name) async {
    try {
      final f = File(p.join(dir.path, name));
      if (!await f.exists()) return null;
      return jsonDecode(await f.readAsString());
    } catch (_) {
      return null;
    }
  }

  final Map<String, Future<void>> _writing = {};

  /// Writes one file at a time (later saves wait for earlier ones), atomically.
  Future<void> _writePrivate(File f, String text) {
    final prev = _writing[f.path] ?? Future.value();
    final next = prev.catchError((_) {}).then((_) => _write(f, text));
    _writing[f.path] = next;
    return next;
  }

  Future<void> _write(File f, String text) async {
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(text, flush: true);
    if (!Platform.isWindows) {
      try {
        await Process.run('chmod', ['600', tmp.path]);
      } catch (_) {}
    }
    await tmp.rename(f.path);
  }

  /// The saved map, null when there's no such file, and an empty map when it can't be read.
  Future<Map?> readPrivate(String name) async {
    if (!await File(p.join(dir.path, name)).exists()) return null;
    final v = await _read(name);
    return v is Map ? v : {};
  }

  Future<void> writePrivate(String name, Map data) => _writePrivate(File(p.join(dir.path, name)), jsonEncode(data));
  Future<void> deletePrivate(String name) async {
    final f = File(p.join(dir.path, name));
    if (await f.exists()) await f.delete();
  }

  Future<void> saveSettings() => _writePrivate(File(p.join(dir.path, 'settings.json')), jsonEncode(settings.toJson()));
  Future<void> savePeers() => _writePrivate(File(p.join(dir.path, 'peers.json')), jsonEncode(peers.values.map((e) => e.toJson()).toList()));
}
