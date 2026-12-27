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
}
