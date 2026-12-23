# Performance

Measured with `./scripts/bench.sh` (numbers saved in `docs/bench.json`). CI and `release.sh` fail if
a number gets more than 20% worse than these limits or the last release.

| What | 0.1.0 | Limit | Standard's goal |
| --- | --- | --- | --- |
| Android APK, arm64 | 12.0 MB | 15 MB | about 15 MB |
| Android APK, 32-bit ARM | 11.8 MB | | |
| Linux app folder | 33 MB (packages: .deb 11 MB, tarball 13 MB) | | installers under 20 MB |
| Linux idle CPU | 0% | 1% | about 0% |
| Linux idle RAM | 219 MB | 230 MB | about 100 MB |

Idle RAM on computers is mostly Flutter's engine and the GPU context; getting it near 100 MB is
open work. Nothing polls while the window is hidden: linked devices are reached with long polling
(the other side answers when something happens), discovery announces every few seconds only while
the app runs, and the clipboard is read only while FluidLink is in front.

Not measured yet: Android startup and frame timing (Macrobenchmark), Windows and macOS numbers.
