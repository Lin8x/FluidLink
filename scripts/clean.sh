#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
flutter clean
rm -rf out
