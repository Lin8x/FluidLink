# Releasing

```bash
./scripts/release.sh            # version from the commits (feat → minor, fix → patch)
./scripts/release.sh --dry-run  # show every step, change nothing
```

It checks you're on a clean, up-to-date `main`, runs lint, tests and benchmarks, bumps `VERSION`
and `pubspec.yaml`, writes `CHANGELOG.md` with git-cliff, commits, makes an SSH-signed tag, pushes
both, and waits for `.github/workflows/release.yml`, which builds every platform, signs `SHA256SUMS`
and publishes the release. Then it runs `./scripts/status.sh`.

One-time: `./scripts/release-setup.sh --secrets` stores the release key, the Android keystore and
their passphrase as GitHub secrets (and makes them first if they don't exist). The offline backup is
in `~/Lin8x-signing-backup/fluidlink/` (encrypted with the signing passphrase).
