# How FluidLink works

One Flutter app for Windows, macOS, Linux and Android. Every screen is shared; Android's system
parts are Kotlin in `android/app/src/main/kotlin/`.

| Where | What |
| --- | --- |
| `lib/core/engine.dart` | This device, linking (6-digit code), and the connection to each linked device (`PeerConn`: finds its address, long-polls its events, reconnects with backoff). |
| `lib/core/server.dart` | The HTTPS server every device runs (its own certificate), routes, and the event queue linked devices long-poll. |
| `lib/core/remote.dart` | Connecting away from home: the door for a tunnel (`RemoteGate`, 127.0.0.1:47831) and the relays that carry the pinned TLS inside a WebSocket. A phone that is out opens streams back on request (`/v1/dial`), so it never accepts connections from the internet. |
| `lib/core/lock.dart` | The PIN or password (Argon2id), when FluidLink locks, and the check before risky actions. |
| `lib/core/guide.dart` | The one source of the "Connect away from home" guide; `dart run tool/guide.dart` writes [remote-access.md](remote-access.md) from it. |
| `lib/core/host.dart` | What this device shares: files, photos, notifications, texts, clipboard, ring, links, media, with the per-device permissions checked on every request. |
| `lib/core/native.dart` | The channel to Android (`Bridge.kt`): MediaStore, notification listener, SMS, clipboard, media sessions, the connection service. Ringing and its notification with Stop are in `Ringer.kt`; on computers in `lib/core/ring_notice.dart`. |
| `lib/core/discovery.dart`, `client.dart` | UDP discovery on port 47830; the pinned-certificate HTTPS client and the pairing code. |
| `lib/core/updates.dart`, `pgp.dart` | In-app updates and the check of `SHA256SUMS.asc` against the release key (Ed25519). |
| `lib/core/screen_host.dart` | The phone's side of screen sharing without developer options. |
| `lib/mirror/` | Screen sharing: `phone_share.dart` (without adb), `adb.dart`, `scrcpy.dart` (scrcpy server protocol: H.264 video, touch/keys/clipboard control), `mirror_view.dart` (libmpv through media_kit, input mapping), `window_app.dart` (a screen or app in its own window), `manager.dart` (finding the phone over adb, shortcuts). |
| `lib/ui/` | The screens, built from `mockups/app/`. `layout.dart` holds every breakpoint. |

## Layout

The layout follows the window, never the device: `AdaptiveLayout` turns the window's width and
height (minus the keyboard) into a `WindowShape` (narrow-tall, medium, wide, very wide, short-wide,
very short), with every breakpoint in `Breakpoints`. Pages live under one `GlobalKey` in `Shell`, so
switching shape keeps the open page, scroll positions, selections and typed text.

## Phone side

On Android, `FlApp` starts the Dart side once per process in a cached engine; `LinkService` (a
connected-device foreground service with the "FluidLink" notification) keeps it running while
devices are linked, so computers can reach the phone with its screen off.

## Screen sharing

The phone's screen needs no adb. `GET /v1/screen/video` (`lib/core/screen_host.dart`) makes the phone
ask the person with Android's own capture prompt (`ShareActivity.kt`), then streams raw H.264 from
`ScreenService.kt` (MediaProjection and the hardware encoder) over the linked connection. Clicks and
keys go back in one long `POST /v1/screen/input` as scrcpy control messages, which `ControlService.kt`,
an accessibility service, carries out. Only the device the screen is shared with can send them. Inside
the phone's app both go over a socket in its private folder. After a broken connection the computer has
30 seconds to come back without a new prompt. `lib/mirror/phone_share.dart` is the computer's side;
`scripts/test-share.sh` tries all of it on an emulator.

### Apps in their own windows

These, and a phone that is locked, still go over adb and scrcpy:

The computer pushes the bundled scrcpy server (`assets/scrcpy/scrcpy-server`, v5.2) to the phone with
adb and starts it with `raw_stream=true`. The video socket's H.264 goes to libmpv through a local
relay with low-latency options; input goes back as scrcpy control messages. An app window asks for
`new_display` and `start_app`, so the app gets its own virtual display that follows the window's size.
Each window is its own FluidLink process (`--mirror=<device> --app=<package>`), which is what lets
shortcuts launch it like a native app.
