import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/dart.dart';
import 'package:flutter/foundation.dart';

import 'native.dart';
import 'server.dart';
import 'store.dart';

/// The PIN (or password) that opens FluidLink on this device, and the check before risky
/// actions. Background connections don't need it: they use this device's own key.
///
/// It guards the app, not the disk: someone who can read this account's files can already read
/// what FluidLink reads. Only an Argon2id hash is saved, and wrong tries are slowed down.
class AppLock extends ChangeNotifier {
  final Store store;
  AppLock(this.store);

  static const _file = 'lock.json';
  static const _memory = 47104, _passes = 1; // KiB; OWASP's Argon2id minimum (46 MiB, 1 pass)

  Map? _saved;
  bool _locked = false;
  DateTime? _left;
  bool get isSet => _saved != null;
  bool get locked => _locked;

  /// "pin" or "password", so the lock screen shows the right box.
  bool get isPin => _saved?['kind'] != 'password';

  /// Whether the fingerprint or face can be used together with it.
  bool biometrics = false;

  /// An unreadable lock file must not open the app: it counts as set, and nothing matches it.
  Future<void> init() async {
    _saved = await store.readPrivate(_file);
    _locked = isSet;
    biometrics = await Native.call<bool>('biometrics').catchError((_) => false) ?? false;
    notifyListeners();
  }

  /// Why [value] can't be used, or null when it's fine.
  static String? problem(String value, {required bool pin}) {
    if (!pin) return value.trim().length < 12 ? 'Use 12 characters or more' : null;
    if (!RegExp(r'^\d{4,12}$').hasMatch(value)) return 'Use 4 to 12 digits';
    final d = value.codeUnits;
    final steps = {for (var i = 1; i < d.length; i++) d[i] - d[i - 1]};
    final easy = steps.length == 1 && (steps.first.abs() <= 1);
    final pairs = value.length.isEven && value == value.substring(0, 2) * (value.length ~/ 2);
    final year = value.length == 4 && (value.startsWith('19') || value.startsWith('20'));
    return easy || pairs || year ? 'That PIN is easy to guess. Choose another one.' : null;
  }

  Future<void> set(String value, {required bool pin}) async {
    final bad = problem(value, pin: pin);
    if (bad != null) throw ArgumentError(bad);
    final r = Random.secure(), salt = List.generate(16, (_) => r.nextInt(256));
    final hash = await _hash(value, salt, _memory, _passes);
    _saved = {'v': 1, 'kind': pin ? 'pin' : 'password', 'salt': base64Encode(salt), 'memory': _memory, 'passes': _passes, 'hash': hash, 'wrong': 0};
    await store.writePrivate(_file, _saved!);
    _locked = false;
    notifyListeners();
  }

  /// How long to wait before the next try: nothing for the first 4 wrong ones, then 30 seconds,
  /// doubling up to an hour. Saved, so restarting the app doesn't reset it.
  Duration get wait {
    final until = DateTime.fromMillisecondsSinceEpoch(_saved?['until'] ?? 0);
    final d = until.difference(DateTime.now());
    if (d.isNegative) return Duration.zero;
    return d > const Duration(hours: 1) ? const Duration(hours: 1) : d; // the clock was changed
  }

  Future<bool>? _checking;

  /// Checks a typed PIN or password. One at a time, so tries can't be run side by side.
  Future<bool> check(String value) async {
    while (_checking != null) {
      await _checking;
    }
    final c = _checking = _check(value);
    try {
      return await c;
    } finally {
      _checking = null;
    }
  }

  Future<bool> _check(String value) async {
    final s = _saved;
    if (s == null || wait > Duration.zero) return false;
    // Counted before checking, so closing the app midway still counts as a try.
    final wrong = (s['wrong'] as int? ?? 0) + 1;
    s['wrong'] = wrong;
    if (wrong >= 5) s['until'] = DateTime.now().add(Duration(seconds: min(3600, 30 << min(wrong - 5, 7)))).millisecondsSinceEpoch;
    await store.writePrivate(_file, s);
    final ok = s['hash'] is String && s['salt'] is String && s['memory'] is int && s['passes'] is int && sameSecret(await _hash(value, base64Decode(s['salt']), s['memory'], s['passes']), s['hash']);
    if (ok) {
      s['wrong'] = 0;
      s.remove('until');
      await store.writePrivate(_file, s);
    }
    notifyListeners();
    return ok;
  }

  /// "Forgot your PIN?": removes the PIN together with every link, so whoever does it gets an
  /// empty FluidLink and none of the other devices' data. [unlinkAll] cuts the links first.
  Future<void> forget(Future<void> Function() unlinkAll) async {
    await unlinkAll();
    await store.deletePrivate(_file);
    _saved = null;
    _locked = false;
    _left = null;
    notifyListeners();
  }

  Future<bool> unlock(String value) async {
    if (!await check(value)) return false;
    _locked = false;
    _left = null;
    notifyListeners();
    return true;
  }

  void lockNow() {
    if (!isSet || _locked) return;
    _locked = true;
    notifyListeners();
  }

  /// The app went to the background (or came back). Locks once it was away long enough.
  void setFront(bool front) {
    if (!front) {
      _left ??= DateTime.now();
      if (store.settings.lockAfter == 0) lockNow();
      return;
    }
    if (awayTooLong(DateTime.now())) lockNow();
    _left = null;
  }

  /// Also asked while in the background, so texts are held as soon as the time is up.
  bool awayTooLong(DateTime now) => _left != null && now.difference(_left!).abs() >= Duration(minutes: store.settings.lockAfter);

  /// Whether new texts should wait for an unlock.
  bool get holding => isSet && store.settings.holdTexts && (_locked || awayTooLong(DateTime.now()));

  /// Asks for the fingerprint or face (Android). False when it didn't match or was canceled.
  Future<bool> touch(String why) async => await Native.call<bool>('biometricPrompt', {'why': why}).catchError((_) => false) ?? false;
}

Future<String> _hash(String value, List<int> salt, int memory, int passes) => Isolate.run(() async {
  final k = await DartArgon2id(memory: memory, iterations: passes, parallelism: 1, hashLength: 32).deriveKeyFromPassword(password: value, nonce: salt);
  return base64Encode(await k.extractBytes());
});
