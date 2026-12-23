#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
dart format --line-length 200 lib test tool
