import 'package:flutter_test/flutter_test.dart';
import 'package:fluidlink/core/firewall.dart';

void main() {
  const on = 'ENABLED=yes\nLOGLEVEL=low\n', off = 'ENABLED=no\n', drop = 'DEFAULT_INPUT_POLICY="DROP"\n';

  test('ufw off: nothing in the way', () {
    expect(ufwState(conf: off, defaults: drop, rules: '').blocking, isFalse);
  });

  test('ufw on, dropping, no rule: blocking, with the fix', () {
    final s = ufwState(conf: on, defaults: drop, rules: '*filter\n:ufw-user-input - [0:0]\nCOMMIT\n');
    expect(s.blocking, isTrue);
    expect(s.sure, isTrue);
    expect(s.fix, contains('sudo ufw allow 47830/tcp'));
    expect(s.fix, contains('47830/udp'));
  });

  test('ufw on with rules for both protocols: open', () {
    const rules =
        '### tuple ### allow tcp 47830 0.0.0.0/0 any 0.0.0.0/0 in\n-A ufw-user-input -p tcp --dport 47830 -j ACCEPT\n'
        '### tuple ### allow udp 47830 0.0.0.0/0 any 0.0.0.0/0 in\n-A ufw-user-input -p udp --dport 47830 -j ACCEPT\n';
    expect(ufwState(conf: on, defaults: drop, rules: rules).blocking, isFalse);
  });

  test('only TCP allowed: still blocks finding devices', () {
    const rules = '-A ufw-user-input -p tcp --dport 47830 -j ACCEPT\n';
    expect(ufwState(conf: on, defaults: drop, rules: rules).blocking, isTrue);
  });

  test('rules not readable without root: may be blocking', () {
    final s = ufwState(conf: on, defaults: drop, rules: null);
    expect(s.blocking, isTrue);
    expect(s.sure, isFalse);
  });

  test('ufw on but accepting by default: open', () {
    expect(ufwState(conf: on, defaults: 'DEFAULT_INPUT_POLICY="ACCEPT"\n', rules: '').blocking, isFalse);
  });

  test('ufw: opened with pkexec, both protocols', () {
    final c = allowCommand(const FirewallState('ufw', true, ufwFix))!;
    expect(c.first, 'pkexec');
    expect(c.last, 'ufw allow 47830/tcp && ufw allow 47830/udp');
  });

  test('firewalld: permanent rule, then reload', () {
    final c = allowCommand(const FirewallState('firewalld', true, firewalldFix))!;
    expect(c.first, 'pkexec');
    expect(c.last, contains('--add-port=47830/tcp --add-port=47830/udp'));
    expect(c.last, endsWith('firewall-cmd --reload'));
  });

  test('Windows: elevated netsh rules, private networks only', () {
    final c = allowCommand(const FirewallState('Windows Firewall', true, windowsFix), windows: true)!;
    expect(c.first, 'powershell');
    expect(c.last, contains('-Verb RunAs'));
    expect(c.last, contains('protocol=TCP localport=47830 profile=private'));
    expect(c.last, contains('protocol=UDP localport=47830 profile=private'));
  });

  test('nothing to run when no firewall is known', () {
    expect(allowCommand(FirewallState.none), isNull);
  });

  test('the outcome of the password prompt', () {
    expect(resultOf(0), AllowResult.done);
    expect(resultOf(126), AllowResult.canceled); // closed the password window
    expect(resultOf(127), AllowResult.canceled); // not allowed
    expect(resultOf(1), AllowResult.failed);
    expect(resultOf(1223, windows: true), AllowResult.canceled);
  });
}
