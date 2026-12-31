#!/usr/bin/env bash
# SPDX-License-Identifier: MPL-2.0
# Stage an allowlist of assets. Nothing is uploaded by this script.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/package.sh
python3 scripts/sources.py
cd dist
tag="v$(python3 -c 'import json; print(json.load(open("versions.json"))["pallida"])')"
sed "s/@TAG@/$tag/g" ../packaging/release.md > RELEASE.md
sha256sum -c SHA256SUMS
assets=(Pallida-AppLoad-arm64.tar.gz Pallida-install.zip Pallida-sources.tar versions.json sources.json VELBUILD)
sha256sum "${assets[@]}" > RELEASE-SHA256SUMS
