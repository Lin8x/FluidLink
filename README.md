<div align="center">

<img src="assets/logo.svg" width="112" alt="FluidLink logo">

# FluidLink

**Your phone and your computers, as one.**

See and control your Android phone from your computer, open its apps in their own windows,<br>
and grab its photos, files, notifications and texts. No account, no cloud.

[![Latest release](https://img.shields.io/github/v/release/Lin8x/FluidLink?style=for-the-badge&label=release)](https://github.com/Lin8x/FluidLink/releases/latest)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue?style=for-the-badge)](LICENSE)
[![No account, no cloud](https://img.shields.io/badge/no%20account-no%20cloud-0a84ff?style=for-the-badge)](#security-and-privacy)

[![Downloads](https://img.shields.io/github/downloads/Lin8x/FluidLink/total?style=flat-square)](https://github.com/Lin8x/FluidLink/releases)
[![CI](https://img.shields.io/github/actions/workflow/status/Lin8x/FluidLink/ci.yml?branch=main&style=flat-square&label=tests)](https://github.com/Lin8x/FluidLink/actions/workflows/ci.yml)
[![License](https://img.shields.io/github/license/Lin8x/FluidLink?style=flat-square)](LICENSE)

[<img src="docs/images/get-windows.svg" height="56" alt="Get FluidLink for Windows">](#windows)
[<img src="docs/images/get-mac.svg" height="56" alt="Get FluidLink for macOS">](#mac)
[<img src="docs/images/get-linux.svg" height="56" alt="Get FluidLink for Linux">](#linux)

[<img src="docs/images/get-android.svg" height="56" alt="Get FluidLink for Android">](#android)

[<img src="docs/images/get-releases.svg" height="56" alt="All releases and downloads">](https://github.com/Lin8x/FluidLink/releases)

</div>

<p align="center">
  <img src="docs/images/card-1.webp" width="32%" alt="Your phone, on your computer. See the battery, the screen and everything else in one window.">
  <img src="docs/images/card-2.webp" width="32%" alt="Photos without the cable. Browse the phone's pictures from your desk.">
  <img src="docs/images/card-3.webp" width="32%" alt="Drag files both ways. Your phone's storage sits next to your desktop.">
  <br><sub>From the design mockup, with made-up devices and photos.</sub>
</p>

**Contents:** [Overview](#overview) · [Features](#features) · [Installation](#installation) ([Windows](#windows), [Mac](#mac), [Linux](#linux), [Android](#android)) · [Linking your devices](#linking-your-devices) · [Screen sharing](#screen-sharing) · [Updating and uninstalling](#updating-and-uninstalling) · [Verifying downloads](#verifying-downloads) · [Security and privacy](#security-and-privacy) · [Coming later](#coming-later) · [Why I made this](#why-i-made-this) · [Building from source](#building-from-source) · [Documentation](#documentation) · [Contributing](#contributing) · [Security](#security) · [License](#license)

## Overview

You're working at your computer and your phone buzzes somewhere under the papers. You dig it out, unlock it, answer with your thumbs, and ten minutes later it buzzes again. If the same company made both your phone and your computer, they'd probably sort this out between them.

FluidLink puts your Android phone on your computer, whoever made the computer. Install it on both, link them once with a 6-digit
code, and from then on the computer can show the phone's screen and use it with the mouse and
keyboard, open any phone app in a window of its own (pin it to your taskbar, Dock or panel),
browse the phone's photos and files, see and answer notifications and texts, and share the
clipboard. You can link several phones, tablets and computers.

<p align="center"><img src="docs/images/screenshot-devices.png" width="860" alt="FluidLink on a computer, showing a linked phone and laptop (made-up devices)"></p>

Devices talk directly over your Wi-Fi, a VPN like Tailscale, or a tunnel you set up for when you're
out, over connections encrypted with TLS 1.3 and pinned to each device's own certificate. There's no account, no server and no tracking.

It's one app for Windows, macOS, Linux and Android, and its layout follows the window: a narrow
window gets the phone layout, a wide one the full sidebar, on any system.

## Features


<p align="center">
  <img src="docs/images/how-it-works.svg" width="600" alt="A phone buzzes. Its message hops onto the computer, and a reply is typed there and sent.">
</p>

<table>
<tr>
<td width="50%" valign="top"><h3>🖥️ See your phone on your computer</h3>Click and type on it too.</td>
<td width="50%" valign="top"><h3>📱 Open one phone app</h3>It gets its own window.</td>
</tr>
<tr>
<td width="50%" valign="top"><h3>🖼️ Grab your photos</h3>New ones show up in seconds.</td>
<td width="50%" valign="top"><h3>📁 Drag files both ways</h3>From phone to computer, or back.</td>
</tr>
<tr>
<td width="50%" valign="top"><h3>🔔 Answer from your keyboard</h3>Texts and alerts show up on the computer.</td>
<td width="50%" valign="top"><h3>📋 Copy here, paste there</h3>Text and pictures.</td>
</tr>
<tr>
<td width="50%" valign="top"><h3>📣 Find your phone</h3>Make it ring, even on silent.</td>
<td width="50%" valign="top"><h3>✋ You decide</h3>Pick what each computer may use.</td>
</tr>
</table>

<details>
<summary><b>See every feature</b></summary>
<br>

- **Screen:** see and control an Android phone or tablet, without developer options: press Start and agree on the phone. Click, scroll and type; Ctrl+V pastes from the computer and Ctrl+C copies back. Full screen (F11) with a small floating toolbar.
- **The phone as an app:** open its whole screen, or any one of its apps, in a resizable window that keeps the phone's shape. Each app runs on its own virtual screen (Android 10+), so the phone stays free. Apps in their own windows need a one-time setup with developer options. Add any of them to your app menu and desktop, then pin them like native apps.
- **Photos:** a live grid (new photos show up within seconds), open any photo in the editor you choose with the edit saved back to the phone as a new version, save to the computer, move, and delete with undo.
- **Files:** the phone's storage and your computer side by side; drag and drop both ways, open a file in your own app and its saves go back to the phone, edit text files in place, copy, move, rename, and delete with undo.
- **Notifications:** see the phone's notifications on the computer and reply from there.
- **Texts:** read and send SMS. For full chats on every device, FluidLink recommends and opens [FluidMessages](https://github.com/Lin8x/FluidMessages).
- **Clipboard:** for each linked device choose Automatic (both ways), Send only, Receive only or Off, or press **Send clipboard** (Ctrl+Shift+C) to send to one device. Text and pictures; copies a password manager marks private are never sent; synced copies leave the clipboard after 2 minutes (adjustable); a short "Copied from …" note when one arrives. On the phone: the notification's **Send clipboard**, a Quick Settings tile, or **Share › FluidLink**.
- **Tools:** ring my phone (even on silent), send a link, media controls, battery and storage.
- **Per-computer permissions on the phone:** choose what each linked computer can use (photos, files, notifications, texts, clipboard, tools).
- **In-app updates:** checks daily, downloads the update, checks its signature, and installs it.

</details>

## Installation

[<img src="docs/images/get-windows.svg" height="60" alt="Get FluidLink for Windows">](#windows)
[<img src="docs/images/get-mac.svg" height="60" alt="Get FluidLink for macOS">](#mac)
[<img src="docs/images/get-linux.svg" height="60" alt="Get FluidLink for Linux">](#linux)
[<img src="docs/images/get-android.svg" height="60" alt="Get FluidLink for Android">](#android)

[<img src="docs/images/get-releases.svg" height="60" alt="All releases and downloads">](https://github.com/Lin8x/FluidLink/releases)

[<img src="docs/images/get-obtainium.svg" height="48" alt="Get it with Obtainium">](#android)
Homebrew, Scoop, winget, Flathub, Snap, AUR and F-Droid: coming soon (see [Coming later](#coming-later)).

### Windows

[<img src="docs/images/get-github.svg" height="48" alt="Download the Windows installer from GitHub">](https://github.com/Lin8x/FluidLink/releases/latest/download/FluidLink-Windows-x64-Setup.exe)
[<img src="docs/images/get-command.svg" height="48" alt="Install with one PowerShell command">](#windows)

- Installer (per user, no admin): [FluidLink-Windows-x64-Setup.exe](https://github.com/Lin8x/FluidLink/releases/latest/download/FluidLink-Windows-x64-Setup.exe)
- Portable, no install: [FluidLink-Windows-x64-Portable.zip](https://github.com/Lin8x/FluidLink/releases/latest/download/FluidLink-Windows-x64-Portable.zip)
- One line in PowerShell (checks the checksum, and the signature if Gpg4win is installed):

  ```powershell
  irm https://raw.githubusercontent.com/Lin8x/FluidLink/main/install.ps1 | iex
  ```

Windows 10 or 11, x64. The installer isn't Authenticode-signed yet, so SmartScreen may say
"Windows protected your PC": choose **More info › Run anyway**. Run the same command again to
update; remove it in Settings › Apps or with `-Uninstall`.

### Mac

Mac builds are paused for now. The last one is
[FluidLink 0.2.0](https://github.com/Lin8x/FluidLink/releases/download/v0.2.0/FluidLink-macOS.dmg)
(macOS 12 or newer, Apple silicon and Intel), without newer features. It isn't notarized, so
Gatekeeper blocks the first open: right-click FluidLink › **Open**, or allow it in System Settings ›
Privacy & Security. Remove it by dragging it to the Trash.

### Linux

[<img src="docs/images/get-appimage.svg" height="48" alt="Download the AppImage">](https://github.com/Lin8x/FluidLink/releases/latest/download/FluidLink-Linux-x86_64.AppImage)
[<img src="docs/images/get-deb.svg" height="48" alt="Download the .deb package">](https://github.com/Lin8x/FluidLink/releases/latest/download/FluidLink-Linux-amd64.deb)
[<img src="docs/images/get-command.svg" height="48" alt="Install with one command">](#linux)

- AppImage, any distribution (carries its own video decoder): [FluidLink-Linux-x86_64.AppImage](https://github.com/Lin8x/FluidLink/releases/latest/download/FluidLink-Linux-x86_64.AppImage)
- Debian, Ubuntu, Mint: [FluidLink-Linux-amd64.deb](https://github.com/Lin8x/FluidLink/releases/latest/download/FluidLink-Linux-amd64.deb)
- Tarball: [FluidLink-Linux-x86_64.tar.gz](https://github.com/Lin8x/FluidLink/releases/latest/download/FluidLink-Linux-x86_64.tar.gz) (needs libmpv: `libmpv2` or `mpv-libs`)
- One line, per user, no root (checks the signature and checksum):

  ```bash
  curl -fsSL https://raw.githubusercontent.com/Lin8x/FluidLink/main/install.sh | bash
  ```

x86-64, glibc 2.38 or newer (Ubuntu 24.04+, Kubuntu 24.04+, Debian 13, Fedora 39+), GTK 3. For screen sharing over USB, your system may need Android udev rules
(`android-udev-rules`). Remove it with `... | bash -s -- --uninstall`, or `sudo apt remove fluidlink`.

### Android

[<img src="docs/images/get-github.svg" height="48" alt="Download the Android app from GitHub">](https://github.com/Lin8x/FluidLink/releases/latest/download/FluidLink-Android-arm64-v8a.apk)
[<img src="docs/images/store-obtainium.svg" height="48" alt="Get it with Obtainium">](https://apps.obtainium.imranr.dev/redirect?r=obtainium://add/https://github.com/Lin8x/FluidLink)

- Most phones (64-bit): [FluidLink-Android-arm64-v8a.apk](https://github.com/Lin8x/FluidLink/releases/latest/download/FluidLink-Android-arm64-v8a.apk)
- Older 32-bit phones: [FluidLink-Android-armeabi-v7a.apk](https://github.com/Lin8x/FluidLink/releases/latest/download/FluidLink-Android-armeabi-v7a.apk)
- Emulators and x86 tablets: [FluidLink-Android-x86_64.apk](https://github.com/Lin8x/FluidLink/releases/latest/download/FluidLink-Android-x86_64.apk)
- Obtainium: add `https://github.com/Lin8x/FluidLink`.

Android 8 or newer. Open the APK and allow installing apps from your browser or file manager when
asked. Texts, notifications and all-files access are asked for only when you turn them on in
**Set up this phone**. FluidLink isn't on Google Play: it reads texts and notifications, which
Play's rules don't allow for an app like this.

## Linking your devices

Open FluidLink on both devices and choose **Link a device**. It goes one step at a time:

1. **Connect them.** The computer shows a code (hidden until you tap **Show the code**) and the phone scans it. Or pick the device under **Nearby**, or type its address and code. The code works once, for 10 minutes, and can be copied or saved as a picture or file.
2. **Compare.** Both screens show the same **6-digit code**.
3. **Choose what to share** and approve.

Then choose a PIN if you like: it locks FluidLink on that device. Rename, test, remove or cut off a lost
device in **Settings › Linked devices**; it loses access right away.

**When you're out:** open **Connect away from home** on a computer that stays on. It guides you through
Cloudflare, Tailscale or another VPN, or your own tunnel, and checks each address. The same steps are in
[docs/remote-access.md](docs/remote-access.md). Controlling the phone's screen still needs your home
network or a USB cable.

Firewall: FluidLink uses **TCP and UDP port 47830** on your local network. If devices don't find
each other, a firewall on the computer is the usual reason (the app shows this under **Link a device ›
Nearby** when nothing turns up, with an **Allow through firewall** button that asks for your password; it is also in Settings › This device). By hand, on Linux with ufw: `sudo ufw allow 47830/tcp && sudo ufw allow 47830/udp`
(after installing the .deb, `sudo ufw allow FluidLink` does the same); with firewalld:
`sudo firewall-cmd --permanent --add-port=47830/tcp --add-port=47830/udp && sudo firewall-cmd --reload`.
Windows and macOS ask the first time FluidLink starts: choose Allow. Guest Wi-Fi networks often keep
devices apart; use the main network. Over the internet, use a VPN and link by address. More in
[docs/linking.md](docs/linking.md).

## Screen sharing

1. On the computer, open **Screen** and press **Start**.
2. On the phone, tap **Show**, then **Share screen**. Android asks this every time, and sharing stops when the phone locks.
3. The first time, the phone offers to let the computer click and type too. That is one switch in Android's accessibility settings, **FluidLink control**. If Android says "Restricted setting", FluidLink shows the two taps that allow it.

You can also start it on the phone: **Screen › Share my screen**.

**Apps in their own windows**, and seeing the phone while it's locked, need Android's developer
options, its debugging bridge (adb) and the open-source [scrcpy](https://github.com/Genymobile/scrcpy)
server. FluidLink shows the steps under **Screen › Apps in their own windows**.

Click and scroll to use the phone; right-click is Back. Your keyboard types on the phone. Press F11
for full screen.

## Updating and uninstalling

FluidLink checks for updates once a day (with some random delay) and tells you when one is ready:
**Settings › About and updates**. It downloads the update, checks that `SHA256SUMS` is signed by the
FluidLink release key and that the file matches it, backs up your settings, then installs it: the
Windows installer, the macOS app, the AppImage, `.deb` (asks for your password through PolicyKit),
tarball or Android APK (Android asks you to confirm). You can switch automatic checks off, check
weekly, download automatically, or get beta versions. Uninstalling is covered under each platform above.

## Verifying downloads

Every release has a `SHA256SUMS` file signed with the FluidLink release key in `SHA256SUMS.asc`.

- Release key: **FluidLink Releases** `<lin8x.github@gmail.com>`, fingerprint
  **`D7B0 166C 24E8 2FD9 5568 9BE1 F5C0 C909 943F E987`** ([docs/release-key.asc](docs/release-key.asc), keys.openpgp.org)
- Android signing certificate SHA-256: **`db2ae52ecb6f62a8830f369438293a5d87525273c76aaad6acec4587d7cd7e91`**

```bash
gpg --import docs/release-key.asc
gpg --verify SHA256SUMS.asc SHA256SUMS
sha256sum --ignore-missing -c SHA256SUMS
```

Step-by-step for every platform: [docs/verify.md](docs/verify.md). The app shows the key and
the check's result in **Settings › About and updates**.

## Security and privacy

- No account, no cloud, no telemetry. Update checks only ask GitHub for the list of releases.
- Each device makes its own key and certificate. Linking checks a 6-digit code that a device in the middle can't match (one side commits to its random number first). After that every connection is TLS with the other device's certificate pinned; a changed certificate is refused until you link again.
- Each linked device has its own secret, compared in constant time. Linking requests are rate-limited and expire.
- The phone decides what each computer can use, and Android's own prompts guard the screen (it asks every time), notifications and texts.
- Deletes from a computer go to FluidLink's trash on the phone first and are kept for 30 days.

- A tunnel only carries the encrypted connection; it can't read it or pretend to be your device.
- A PIN or password can lock the app and is asked again before risky actions.

Details, known limits and what isn't done yet (encryption at rest, keys in secure hardware, recovery words): [SECURITY.md](SECURITY.md). Don't call it audited: nobody has reviewed it yet.

## Coming later

Not in 0.1.0, planned next: phone as webcam, hotspot, calls, touchpad and presenter remote, seeing
and controlling another computer, Linux and other computers as the "phone" side for screen view
and notifications, dragging photos straight onto the desktop, package managers (Homebrew,
Scoop, winget, Flathub, Snap, AUR, F-Droid), an RPM package, iOS and a web version.

## Why I made this

Phones and computers from the same company work together nicely, and that's a big part of why people keep buying both from it. I wanted the same thing with the phone and the computer I already had.

In 2022 a man told Tim Cook that he couldn't send his mum certain videos, because he had an iPhone and she didn't, and asked if Apple would fix it. Cook's answer was ["Buy your mom an iPhone."](https://www.npr.org/2022/09/08/1121756012/iphone-android-text-message-green-blue-tim-cook) Apple had already talked about this in private. Years before, one of its executives [wrote in an email](https://www.theverge.com/2021/4/9/22375128/apple-imessage-android-eddy-cue-emails-epic-deposition) that putting iMessage on Android would make it easier for iPhone families to give their kids Android phones. The green bubble was a decision, and it sells iPhones.

Samsung does its own version of this. It ran ads making fun of Apple for taking away the headphone jack, and when it took away its own, it [quietly took the ads down](https://appleinsider.com/articles/19/08/08/samsung-removes-ads-mocking-apple-after-removing-headphone-jack).

After a while you see it everywhere. Your phone or your app won't do some ordinary thing, and you assume it must be hard. Usually it isn't. Somebody worked out that they'd make more money if you couldn't. That bothers me, because tech is the one place where a person with an idea can make almost anything, and most people only ever get to see the fences. You should have some of that freedom too.

So I want there to be free, open source versions of the apps we use every day. They should be safe, with all the code out in the open so anyone can check it. You should be able to back them up, and they should feel good enough that you'd put them on your mum's phone. I build them with AI because that's the quickest way for me to get an app to that point, keep it free, and still add the things people ask for. If something is missing or broken, [tell me](https://github.com/Lin8x/FluidLink/issues).

If you'd like to help me keep going, you can [support me on PayPal](https://paypal.me/parprogrammer) (@parprogrammer). The apps stay free either way.

<br>

## Building from source

```bash
./scripts/setup.sh      # Flutter packages (and the Linux libraries, with sudo)
./scripts/dev.sh        # run with hot reload
./scripts/test.sh       # tests; add --device <adb serial> for the phone end-to-end test
./scripts/build.sh      # release packages for this computer into out/
```

Needs Flutter 3.50. See [docs/architecture.md](docs/architecture.md).

## Documentation

- [How it works](docs/architecture.md)
- [Linking devices and firewall ports](docs/linking.md)
- [Verifying downloads](docs/verify.md)
- [Releasing](docs/releasing.md)
- [Mockups](mockups/README.md)

## Contributing

Issues are welcome. Outside pull requests are reviewed and merged locally into `main`.
See [CONTRIBUTING.md](CONTRIBUTING.md).

## Security

Please report security problems privately: see [SECURITY.md](SECURITY.md).

## License

[Apache-2.0](LICENSE). Includes the scrcpy server (Apache-2.0) and uses libmpv (LGPL) on computers; see [NOTICE](NOTICE).
