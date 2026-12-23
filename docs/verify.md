# Verifying a FluidLink download

Every release has `SHA256SUMS` (the checksum of every file) and `SHA256SUMS.asc` (a signature of
it by the FluidLink release key).

- **Release key:** FluidLink Releases `<lin8x.github@gmail.com>`, Ed25519
- **Fingerprint:** `D7B0 166C 24E8 2FD9 5568 9BE1 F5C0 C909 943F E987`
- **Public key:** [release-key.asc](release-key.asc), also on keys.openpgp.org
- **Android signing certificate (SHA-256):** `db2ae52ecb6f62a8830f369438293a5d87525273c76aaad6acec4587d7cd7e91`

FluidLink's own updater checks the same signature and checksum before it installs anything.

## Linux and macOS

```bash
gpg --import release-key.asc            # or: gpg --recv-keys D7B0166C24E82FD955689BE1F5C0C909943FE987
gpg --verify SHA256SUMS.asc SHA256SUMS  # must say: Good signature from "FluidLink Releases"
sha256sum --ignore-missing -c SHA256SUMS   # macOS: shasum -a 256 --ignore-missing -c SHA256SUMS
```

Or, from a clone of the repository: `./scripts/verify.sh <folder with the downloads>`.

## Windows (PowerShell)

```powershell
(Get-FileHash .\FluidLink-Windows-x64-Setup.exe -Algorithm SHA256).Hash.ToLower()
Select-String FluidLink-Windows-x64-Setup.exe .\SHA256SUMS
```

The two must match. With [Gpg4win](https://gpg4win.org): `gpg --verify SHA256SUMS.asc SHA256SUMS`.

## Android

```bash
apksigner verify --print-certs FluidLink-Android-arm64-v8a.apk
```

The `SHA-256 digest` must be `db2ae52ecb6f62a8830f369438293a5d87525273c76aaad6acec4587d7cd7e91`.
Android itself refuses an update signed by any other key.

## If the key ever changes

A new key would be signed by this one, announced in a signed notice, and this fingerprint kept
here as retired.
