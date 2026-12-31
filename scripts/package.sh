#!/usr/bin/env bash
# SPDX-License-Identifier: MPL-2.0
set -euo pipefail
cd "$(dirname "$0")/.."
umask 022
./scripts/build.sh arm64
./scripts/firefox-config.sh runtime
python3 scripts/brand.py
python3 scripts/check-libs.py
python3 scripts/package.py
