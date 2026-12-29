/// The one source for "Connect away from home": the guide in the app and docs/remote-access.md
/// (written by `dart run tool/guide.dart`) both come from here, so they can't disagree.
library;

const kGate = 'localhost:47831';

enum Check { none, address, vpn }

class GuideStep {
  final String title, text;

  /// Values to copy: label and value.
  final List<(String, String)> copies;

  /// The page to open, and which button on it to look for (drawn in the app).
  final String? url, where, button;
  final Check check;
  final bool warn;
  const GuideStep(this.title, this.text, {this.copies = const [], this.url, this.where, this.button, this.check = Check.none, this.warn = false});
}

class Guide {
  final String id, name, sub;
  final List<GuideStep> steps;
  final String? more;
  const Guide(this.id, this.name, this.sub, this.steps, {this.more});
}

const _address = GuideStep('Enter the address', 'Type or paste it. FluidLink checks that it really leads to this computer.', check: Check.address);

const guides = [
  Guide('cf', 'Cloudflare', 'Free. You need your own domain name, which has a small yearly fee.', [
    GuideStep(
      'Protect your Cloudflare account',
      'Turn on a passkey, security key or authenticator app there. Whoever controls that account controls your connection. FluidLink can’t see this setting, so it takes your word for it.',
      url: 'https://dash.cloudflare.com/profile/authentication',
      where: 'My Profile › Authentication',
      button: 'Add',
    ),
    GuideStep(
      'Make a tunnel',
      'Sign in to Cloudflare, open Networking, then Tunnels. Choose Create a tunnel and give it this name.',
      copies: [('Name', 'fluidlink')],
      url: 'https://dash.cloudflare.com/?to=/:account/tunnels',
      where: 'Networking › Tunnels',
      button: 'Create a tunnel',
    ),
    GuideStep(
      'Run Cloudflare’s command here',
      'Choose this computer’s system. Cloudflare shows a command: run it in a terminal on this computer, wait until Cloudflare says it’s connected, then choose Continue. The command contains a secret, so don’t share it.',
      where: 'Install and run',
      button: 'Copy',
    ),
    GuideStep(
      'Give it an address',
      'In the tunnel, open Routes, choose Add route, then Published application. Pick your domain and use these values.',
      copies: [('Subdomain', 'fluidlink'), ('Service URL', 'http://$kGate')],
      url: 'https://dash.cloudflare.com/?to=/:account/tunnels',
      where: 'fluidlink › Routes › Published application',
      button: 'Add route',
    ),
    _address,
  ], more: 'No domain name? Tailscale works without one.'),
  Guide('vpn', 'Tailscale or another VPN', 'No domain name needed. Installs one more app on each device.', [
    GuideStep(
      'Install Tailscale on this computer',
      'Open it and sign in. Already use WireGuard or ZeroTier? Turn it on here instead.',
      url: 'https://tailscale.com/download',
      where: 'tailscale.com/download',
      button: 'Download',
      check: Check.vpn,
    ),
    GuideStep(
      'Install it on your other devices',
      'Sign in with the same account on each one. FluidLink tells them this computer’s VPN address the next time they connect at home.',
      url: 'https://tailscale.com/download',
      where: 'The app store on your phone',
      button: 'Install',
    ),
  ]),
  Guide('other', 'Another tunnel', 'Tailscale Funnel, ngrok or a similar one. Paste its web address.', [
    GuideStep(
      'Start your tunnel',
      'Point it at FluidLink on this computer. With Tailscale Funnel or ngrok, one of these commands does it.',
      copies: [('Goes to', 'http://$kGate'), ('Tailscale Funnel', 'tailscale funnel --bg 47831'), ('ngrok', 'ngrok http 47831')],
    ),
    _address,
  ]),
  Guide('self', 'Your own tunnel server', 'Pangolin, frp or rathole on a server you rent.', [
    GuideStep(
      'Connect this computer to your server',
      'Use the settings for the program your server runs. Fill in your server’s name and secret.',
      copies: [
        ('Pangolin: make a site, run its command here, then add an HTTPS resource that goes to', 'http://$kGate'),
        (
          'frpc.toml',
          'serverAddr = "YOUR-SERVER"\nserverPort = 7000\nauth.token = "YOUR-SECRET"\n\n[[proxies]]\nname = "fluidlink"\ntype = "tcp"\nlocalIP = "127.0.0.1"\nlocalPort = 47831\nremotePort = 47831',
        ),
        ('rathole client.toml', '[client]\nremote_addr = "YOUR-SERVER:2333"\n\n[client.services.fluidlink]\ntoken = "YOUR-SECRET"\nlocal_addr = "127.0.0.1:47831"'),
      ],
    ),
    GuideStep(
      'Give it a web address on your server',
      'Pangolin does this by itself. With frp or rathole, your server’s web server adds the https:// address. These are settings for Caddy. Keep port 47831 closed to the outside on the server.',
      copies: [('Caddyfile on the server', 'link.YOUR-DOMAIN {\n  reverse_proxy 127.0.0.1:47831\n}')],
    ),
    _address,
  ]),
  Guide('proxy', 'Your own domain and web server', 'Advanced. Opens a port on your router.', [
    GuideStep(
      'This opens your home network',
      'It needs an open port on your router, and people can see your home’s internet address. Cloudflare avoids both. Strangers can knock, although FluidLink gives them nothing.',
      warn: true,
    ),
    GuideStep('Send port 443 to this computer', 'In your router’s settings, forward it to this computer, where your web server runs.', copies: [('Port', '443')]),
    GuideStep('Add this to your web server', 'Ready-made settings for Caddy on this computer.', copies: [('Caddyfile', 'link.YOUR-DOMAIN {\n  reverse_proxy 127.0.0.1:47831\n}')]),
    _address,
  ]),
];

Guide? guideOf(String id) => guides.where((g) => g.id == id).firstOrNull;

/// What's going wrong, why, and where the button goes.
const troubles = [
  ('It works at home but not away', 'Your devices need a way to meet when you’re out, and one computer at home has to stay on.', 'Open the guide', 'away'),
  ('It keeps asking for my PIN', 'FluidLink locks after you leave it. You can make that time longer.', 'Change the time', 'security'),
  ('It never connects to the right computer', 'If another computer answers at an address, FluidLink stops before sending anything. The test shows where.', 'Test the connection', 'test'),
  (
    'My web address stopped working',
    'The tunnel may have stopped, or its provider may be blocking FluidLink (Cloudflare’s Bot Fight Mode can). The guide checks the address again.',
    'Check the address',
    'away',
  ),
  ('Sending files stops partway', 'Very slow connections can cut off big files. Send them again on your home network.', 'Test the connection', 'test'),
  ('The shared screen doesn’t work away', 'Controlling the phone’s screen needs your home network or a USB cable.', 'Test the connection', 'test'),
  ('I lost a device', 'Cut it off now, on each of your other devices. They keep working.', 'Choose the lost device', 'devices'),
  ('I want to change how I connect', 'Pick a new way. Your devices stay linked.', 'Choose another way', 'away'),
];

/// docs/remote-access.md
String guideMarkdown() {
  final b = StringBuffer('''
<!-- Written by `dart run tool/guide.dart` from lib/core/guide.dart. Change it there. -->

# Connect away from home

Your phone and computers can stay connected when you're out. One linked computer at home stays on
and is the meeting point. In FluidLink on that computer, open **Connect away from home**: it shows
these same steps and checks them for you.

Everything stays encrypted between your own devices. The tunnel or VPN only carries traffic it
can't read, and you can change it at any time without linking your devices again.

FluidLink waits for the tunnel at `http://$kGate`, on that computer only. Strangers who find the
address get an empty "not found" answer. Controlling the phone's screen still needs your home
network or a USB cable.
''');
  for (final (i, g) in guides.indexed) {
    b.write('\n## ${g.name}${i == 0 ? ' (recommended)' : ''}\n\n${g.sub}\n');
    for (final (n, s) in g.steps.indexed) {
      b.write('\n${n + 1}. **${s.title}.** ${s.text}\n');
      if (s.url != null) b.write('\n   Page: <${s.url}>\n');
      for (final (l, v) in s.copies) {
        b.write('\n   $l:\n\n   ```\n${v.split('\n').map((x) => x.isEmpty ? '' : '   $x').join('\n')}\n   ```\n');
      }
    }
    if (g.more != null) b.write('\n${g.more}\n');
  }
  b.write('\n## What\'s going wrong?\n');
  for (final (q, a, _, _) in troubles) {
    b.write('\n- **$q.** $a');
  }
  return '$b\n';
}
