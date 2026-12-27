import 'dart:io';

import 'discovery.dart';

/// What this computer's firewall does to FluidLink's port, for the "nothing found" help.
class FirewallState {
  final String name; // ufw, firewalld, or '' when none was found
  final bool blocking; // drops FluidLink's port, or may (see [sure])
  final bool sure; // false when its rules can't be read without root
  final String? fix; // the command that opens it
  const FirewallState(this.name, this.blocking, this.fix, {this.sure = true});
  static const none = FirewallState('', false, null);
}

/// The commands that open FluidLink's port (TCP for connections, UDP for finding devices).
const ufwFix = 'sudo ufw allow $kPort/tcp && sudo ufw allow $kPort/udp';
const firewalldFix = 'sudo firewall-cmd --permanent --add-port=$kPort/tcp --add-port=$kPort/udp && sudo firewall-cmd --reload';

/// Reads ufw's own files (no root needed): is it on, does it drop incoming traffic, and is there
/// a rule for FluidLink's port.
FirewallState ufwState({required String conf, required String defaults, required String? rules}) {
  final enabled = RegExp(r'^\s*ENABLED\s*=\s*yes', multiLine: true).hasMatch(conf);
  if (!enabled) return FirewallState.none;
  final drops = RegExp(r'^\s*DEFAULT_INPUT_POLICY\s*=\s*"?(DROP|REJECT)', multiLine: true).hasMatch(defaults);
  // ufw writes "### tuple ### allow tcp 47830 ..." and "-A ufw-user-input -p tcp --dport 47830 -j ACCEPT".
  // Without root, ufw's rules can't be read: it may or may not have a rule for FluidLink.
  if (rules == null) return drops ? const FirewallState('ufw', true, ufwFix, sure: false) : FirewallState.none;
  final lines = rules.split('\n');
  bool allows(String proto) =>
      lines.any((l) => l.contains('--dport $kPort') && l.contains('-p $proto') && l.contains('ACCEPT')) ||
      lines.any((l) => RegExp('^### tuple ### allow (any|$proto) $kPort\\b').hasMatch(l)) ||
      lines.any((l) => l.startsWith('### tuple ### allow') && l.contains('FluidLink'));
  final blocked = drops && !(allows('tcp') && allows('udp'));
  return FirewallState('ufw', blocked, blocked ? ufwFix : null);
}

Future<FirewallState> firewallState() async {
  if (!Platform.isLinux) return FirewallState.none;
  try {
    final conf = File('/etc/ufw/ufw.conf');
    if (conf.existsSync()) {
      final rules = File('/etc/ufw/user.rules');
      final s = ufwState(
        conf: await conf.readAsString(),
        defaults: await File('/etc/default/ufw').readAsString().catchError((_) => 'DEFAULT_INPUT_POLICY="DROP"'),
        rules: await rules.readAsString().then<String?>((v) => v).catchError((_) => null),
      );
      if (s.name.isNotEmpty) return s;
    }
    final fw = await Process.run('systemctl', ['is-active', 'firewalld']);
    if ('${fw.stdout}'.trim() == 'active') {
      // Checking its rules needs root; firewalld's default zone drops unknown ports.
      return const FirewallState('firewalld', true, firewalldFix, sure: false);
    }
  } catch (_) {}
  return FirewallState.none;
}
