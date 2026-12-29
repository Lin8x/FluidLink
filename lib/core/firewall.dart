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

/// [opened]: FluidLink opened the port itself before (ufw's rules can't be read to check).
Future<FirewallState> firewallState({bool opened = false}) async {
  if (Platform.isWindows) return opened ? FirewallState.none : windowsFirewallState();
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
      if (s.name.isNotEmpty) return opened && !s.sure ? FirewallState.none : s;
    }
    final fw = await Process.run('systemctl', ['is-active', 'firewalld']);
    if ('${fw.stdout}'.trim() == 'active') {
      // Checking its rules needs root; firewalld's default zone drops unknown ports.
      return opened ? FirewallState.none : const FirewallState('firewalld', true, firewalldFix, sure: false);
    }
  } catch (_) {}
  return FirewallState.none;
}

// ------------------------------------------------------------------ opening the port

const winRule = 'FluidLink';

/// What Windows needs: two inbound rules for FluidLink's port, on private networks only.
const windowsFix =
    'netsh advfirewall firewall add rule name="$winRule" dir=in action=allow protocol=TCP localport=$kPort profile=private && '
    'netsh advfirewall firewall add rule name="$winRule" dir=in action=allow protocol=UDP localport=$kPort profile=private';

/// The program and arguments that open the port with admin rights, asking for the password the
/// system's own way: pkexec on Linux (a password window), a UAC prompt on Windows. Null where
/// there's nothing to run (macOS asks by itself the first time FluidLink starts).
List<String>? allowCommand(FirewallState s, {bool windows = false}) {
  if (windows) {
    // Start-Process -Verb RunAs shows the UAC prompt; -Wait gives us its exit code.
    const args = [
      'advfirewall firewall add rule name=$winRule dir=in action=allow protocol=TCP localport=$kPort profile=private',
      'advfirewall firewall add rule name=$winRule dir=in action=allow protocol=UDP localport=$kPort profile=private',
    ];
    final ps = args.map((a) => "\$p = Start-Process netsh -ArgumentList '$a' -Verb RunAs -Wait -PassThru -WindowStyle Hidden; if (\$p.ExitCode -ne 0) { exit \$p.ExitCode }").join('; ');
    return ['powershell', '-NoProfile', '-Command', ps];
  }
  switch (s.name) {
    case 'ufw':
      return ['pkexec', 'sh', '-c', 'ufw allow $kPort/tcp && ufw allow $kPort/udp'];
    case 'firewalld':
      return ['pkexec', 'sh', '-c', 'firewall-cmd --permanent --add-port=$kPort/tcp --add-port=$kPort/udp && firewall-cmd --reload'];
  }
  return null;
}

/// How opening the port went.
enum AllowResult { done, canceled, noTool, failed }

/// pkexec answers 126 when the person closes the password window, 127 when they aren't allowed.
AllowResult resultOf(int code, {bool windows = false}) {
  if (code == 0) return AllowResult.done;
  if (!windows && (code == 126 || code == 127)) return AllowResult.canceled;
  if (windows && code == 1223) return AllowResult.canceled; // ERROR_CANCELLED from UAC
  return AllowResult.failed;
}

/// Opens FluidLink's port in this computer's firewall, asking for the admin password.
Future<AllowResult> allowThroughFirewall(FirewallState s) async {
  final cmd = allowCommand(s, windows: Platform.isWindows);
  if (cmd == null) return AllowResult.noTool;
  try {
    final r = await Process.run(cmd.first, cmd.skip(1).toList());
    final out = '${r.stderr}${r.stdout}'.toLowerCase();
    if (Platform.isWindows && out.contains('canceled by the user')) return AllowResult.canceled;
    return resultOf(r.exitCode, windows: Platform.isWindows);
  } on ProcessException {
    return AllowResult.noTool; // pkexec isn't installed: the copyable command still works
  }
}

/// Windows: is there already an inbound rule for FluidLink? (Windows also asks on first start.)
Future<FirewallState> windowsFirewallState() async {
  try {
    final r = await Process.run('netsh', ['advfirewall', 'firewall', 'show', 'rule', 'name=$winRule']);
    if (r.exitCode == 0 && '${r.stdout}'.contains('$kPort')) return FirewallState.none;
    return const FirewallState('Windows Firewall', true, windowsFix, sure: false);
  } catch (_) {
    return FirewallState.none;
  }
}
