# Linking devices

Every way of linking ends the same way: both devices show the same 6-digit code, you check it,
and the device being asked approves. Then they trust each other's certificate only.

## Find nearby

Each FluidLink announces itself on the local network with a small UDP message (multicast group
`239.255.47.30` and broadcast, port **47830**), holding its name, kind, port and certificate
fingerprint, never a secret. Linked devices also use this to find each other again when their
address changes. Turn it off in **Settings › This device**; a QR code or typed one-time code still works.

## QR code and typing it in

**Show a code** (hidden until you tap it) encodes `fluidlink://pair?h=<addresses>&p=<port>&fp=<fingerprint>&c=<one-time code>&n=<name>`.
The one-time code is valid for 10 minutes and works once. **Type an address and code** takes the
same parts by hand. The code can be copied, or saved as a picture or a text file; copies aren't sent by clipboard
sharing and clear after a minute. To use FluidLink when you're out, see [Connect away from home](remote-access.md).

## The 6-digit code

Device A connects to B over TLS and notes B's certificate fingerprint. A sends a commitment
`SHA-256(nA)` to a random number; B answers with its own random `nB`; A reveals `nA` and a fresh
shared secret. Both show `SHA-256(fingerprints | nonces) mod 1 000 000`. Because A commits before
seeing `nB`, a device in the middle can't search for a matching code. After approval both pin each
other's certificate; a changed certificate is refused until you link again. Linking requests expire
after 5 minutes and are limited to 10 a minute.

## Firewall

Allow **TCP and UDP 47830** on private networks. Screen sharing uses the same connection.
Only phone apps in their own windows use adb: over USB nothing else is needed; wireless debugging uses
the ports the phone shows on its Wireless debugging screen.

## Step by step

Open FluidLink on both and choose **Link a device**. Scan the code, pick the device under Nearby, or type
its address. Check that both show the same 6 digits, choose what to share, and approve. **Linked devices**
lists every link, with Unlink on each one, Test connection, Rename and Lost device.

## The same device again

A device that links again with the same key keeps its entry, name and settings. After a reinstall or
reset it has a new key, so it links like any new device. Once it is connected, and an older entry of the
same kind has the same model or name and isn't connected, FluidLink asks whether they are the same. A
match only leads to the question; it grants nothing. "Yes" keeps the old name and settings (never
allowing more than either entry did) and removes the old key. "No" keeps both and isn't asked again.
