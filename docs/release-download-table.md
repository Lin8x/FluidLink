
### Which file to download

| For | File |
| --- | --- |
| Windows 10 or 11 | `FluidLink-Windows-x64-Setup.exe` (or `FluidLink-Windows-x64-Portable.zip`, no install) |
| macOS 12 or newer (Apple silicon and Intel) | `FluidLink-macOS.dmg` |
| Linux (any) | `FluidLink-Linux-x86_64.AppImage` |
| Linux (Debian, Ubuntu, Mint) | `FluidLink-Linux-amd64.deb` |
| Linux (tarball) | `FluidLink-Linux-x86_64.tar.gz` |
| Android 8 or newer, most phones | `FluidLink-Android-arm64-v8a.apk` |
| Older 32-bit Android phones | `FluidLink-Android-armeabi-v7a.apk` |

`SHA256SUMS` lists every file's checksum and is signed in `SHA256SUMS.asc` with the FluidLink
release key (`fluidlink-release-key.asc`, fingerprint `D7B0 166C 24E8 2FD9 5568 9BE1 F5C0 C909 943F E987`).
See [docs/verify.md](https://github.com/Lin8x/FluidLink/blob/main/docs/verify.md).

The macOS app isn't notarized yet: the first time, right-click it and choose Open. Windows may show
SmartScreen ("Windows protected your PC"): choose More info › Run anyway.
