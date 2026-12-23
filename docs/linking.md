# Linking devices

Every way of linking ends the same way: both devices show the same 6-digit code, you check it,
and the device being asked approves. Then they trust each other's certificate only.

## Find nearby

Each FluidLink announces itself on the local network with a small UDP message (multicast group
`239.255.47.30` and broadcast, port **47830**), holding its name, kind, port and certificate
fingerprint, never a secret. Linked devices also use this to find each other again when their
address changes. Turn it off in **Settings › This device**; a QR code or typed one-time code still works.

## QR code and typing it in

**Show QR code** encodes `fluidlink://pair?h=<addresses>&p=<port>&fp=<fingerprint>&c=<one-time code>&n=<name>`.
The one-time code is valid for 10 minutes and works once. **Type it in** takes the same parts by hand.
Over the internet, put both devices on a VPN (Tailscale, ZeroTier or WireGuard) and use its address.

## The 6-digit code

Device A connects to B over TLS and notes B's certificate fingerprint. A sends a commitment
`SHA-256(nA)` to a random number; B answers with its own random `nB`; A reveals `nA` and a fresh
shared secret. Both show `SHA-256(fingerprints | nonces) mod 1 000 000`. Because A commits before
seeing `nB`, a device in the middle can't search for a matching code. After approval both pin each
other's certificate; a changed certificate is refused until you link again. Linking requests expire
after 5 minutes and are limited to 10 a minute.

## Firewall

Allow **TCP and UDP 47830** on private networks. Screen sharing uses adb: over USB nothing else is
needed; wireless debugging uses the ports the phone shows on its Wireless debugging screen.

## Step by step

Open FluidLink on both → **Link** → Find nearby, Show/Scan QR code, or Type it in → check the code →
approve → on the phone choose what the computer can use → **Settings › Linked devices › Test connection**.
