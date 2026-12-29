# Security

## Reporting a problem

Please email **lin8x.github@gmail.com** with "FluidLink security" in the subject, or open a
[private security advisory](https://github.com/Lin8x/FluidLink/security/advisories/new). Please don't
open a public issue for it.

## Release key

Releases are signed with **FluidLink Releases** `<lin8x.github@gmail.com>`, fingerprint
`D7B0 166C 24E8 2FD9 5568 9BE1 F5C0 C909 943F E987` ([docs/release-key.asc](docs/release-key.asc)).
Android APKs are signed with the certificate `db2ae52ecb6f62a8830f369438293a5d87525273c76aaad6acec4587d7cd7e91`.
How to check: [docs/verify.md](docs/verify.md).

## How FluidLink protects you

- Each device makes its own EC P-256 key and self-signed certificate. Devices link by checking a
  6-digit code built from both certificates and both random numbers, one committed in advance.
- Every connection afterwards is TLS 1.3 (BoringSSL, with the hybrid post-quantum key exchange
  X25519MLKEM768 when both sides support it) with the other device's certificate pinned; a changed certificate is refused. Each linked device has its own 256-bit secret, sent only in
  a header and compared in constant time. Unlinking removes it on both sides at once.
- Linking requests expire after 5 minutes and are limited to 10 a minute. One-time codes from QR codes
  last 10 minutes and work once.
- The phone checks its per-computer permissions on every request; shared files stay inside the
  phone's storage (or the computer's home folder) and paths can't climb out of it.
- Away from home, a tunnel or proxy only carries that same pinned TLS connection, nested inside its own.
  It can't read or change anything, or pretend to be one of your devices. Its traffic arrives on a
  separate listener on the meeting-point computer (127.0.0.1:47831) that accepts only linked devices
  that prove it with a signed, one-time request at most 2 minutes old. That listener has no linking
  routes, and what a request may do depends on the listener, never on a header.
- A PIN or password can lock the app, and risky actions (approving or removing devices, changing
  security settings) ask for it again. It's kept as an Argon2id hash, and wrong tries are slowed down.
  On Android 11 and later the fingerprint or face is asked for too.
- Updates are only installed after `SHA256SUMS` is verified against the release key and the file
  matches its checksum.

## Known limits

- The tunnel or VPN provider can see when your devices connect and how much they send, and can block them.
- The PIN guards the app, not the files on disk: someone who can read your user account's files can
  read FluidLink's list of linked devices and their secrets.
- Malware on a linked device, or a stolen release key, can get around all of this.

## Not done yet (planned)

Encrypting FluidLink's own data at rest, keeping keys in the system keychain or a secure chip,
post-quantum signatures, recovery words, automatic Cloudflare setup with a pass per device at
Cloudflare's edge, fingerprint unlock outside Android, and storing only hashes of device secrets.
FluidLink has not had a third-party security review.
