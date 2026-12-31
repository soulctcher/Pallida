#!/usr/bin/env bash
# SPDX-License-Identifier: MPL-2.0
# Stage an allowlist of assets. Nothing is uploaded by this script.
set -euo pipefail
cd "$(dirname "$0")/.."
./scripts/package.sh
# Exercise the recipe with only its release inputs on every build. Registry
# tooling supplies these paths when it runs the same function in its image.
(
    srcdir=$(mktemp -d "$PWD/build/release.XXXXXXXX")
    trap 'rm -rf -- "$srcdir"' EXIT
    export GOCACHE="${GOCACHE:-$PWD/build/go-cache}" GOWORK=off
    source dist/VELBUILD
    builddir="$srcdir/$pkgname-$pkgver"
    pkgdir="$srcdir/pkg"
    tar -xzf dist/Pallida-app-source.tar.gz -C "$srcdir"
    tar -xzf dist/Pallida-runtime-arm64.tar.gz -C "$srcdir"
    (build)
    (package)
    managed="$pkgdir/home/root/.vellum/share/pallida"
    cmp build/arm64/Pallida/resources.rcc "$managed/resources.rcc"
    diff -qr --no-dereference build/runtime "$managed/runtime"
)
python3 scripts/audit.py
python3 scripts/sources.py
cd dist
unzip -p Pallida-AppLoad.zip Pallida/licenses/notices/sources.json | cmp sources.json -
sha256sum -c SHA256SUMS
assets=(Pallida-AppLoad.zip Pallida-Linux-installer.zip Pallida-sources.tar Pallida-app-source.tar.gz Pallida-runtime-arm64.tar.gz versions.json sources.json VELBUILD RESOURCE-AUDIT.md)
sha256sum "${assets[@]}" > RELEASE-SHA256SUMS
