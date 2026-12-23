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
- Every connection afterwards is TLS (the platform's TLS 1.2/1.3) with the other device's certificate
  pinned; a changed certificate is refused. Each linked device has its own 256-bit secret, sent only in
  a header and compared in constant time. Unlinking removes it on both sides at once.
- Linking requests expire after 5 minutes and are limited to 10 a minute. One-time codes from QR codes
  last 10 minutes and work once.
- The phone checks its per-computer permissions on every request; shared files stay inside the
  phone's storage (or the computer's home folder) and paths can't climb out of it.
- Updates are only installed after `SHA256SUMS` is verified against the release key and the file
  matches its checksum.

## Not done yet (planned)

These parts of the project standard aren't in 0.1.0: encrypting FluidLink's own data at rest (the
list of linked devices and their secrets is a file readable only by your user), hybrid post-quantum
key exchange, a PIN or password lock for the app, storing only hashes of device secrets, and keeping
keys in the system keychain. FluidLink has not had a third-party security review.
