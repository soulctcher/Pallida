#!/usr/bin/env bash
# SPDX-License-Identifier: MPL-2.0
# Stage an allowlist of assets. Nothing is uploaded by this script.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/package.sh
tag="v$(python3 -c 'import json; print(json.load(open("dist/versions.json"))["pallida"])')"
sed "s/@TAG@/$tag/g" packaging/release.md > dist/RELEASE.md
python3 scripts/audit.py
python3 scripts/sources.py
cd dist
sha256sum -c SHA256SUMS
assets=(Pallida-AppLoad-arm64.tar.gz Pallida-install.zip Pallida-sources.tar versions.json sources.json VELBUILD RESOURCE-AUDIT.md)
sha256sum "${assets[@]}" > RELEASE-SHA256SUMS
