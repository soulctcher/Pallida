#!/usr/bin/env bash
# SPDX-License-Identifier: MPL-2.0
# Stage an allowlist of assets. Nothing is uploaded by this script.
set -euo pipefail
cd "$(dirname "$0")/.."
if (( $# > 1 )) || [[ ${1:-} != "" && $1 != --local ]]; then
    echo "Usage: $0 [--local]" >&2
    exit 2
fi
./scripts/package.sh
python3 scripts/registry.py "$@"
if [[ ${1:-} != --local ]]; then
    python3 scripts/registry.py --verify
fi
# Rehearse the package manager's unpack, build and install steps. Only the
# application checkout is unpacked before the upstream signature checks.
(
    srcdir=$(mktemp -d "$PWD/build/release.XXXXXXXX")
    trap 'rm -rf -- "$srcdir"' EXIT
    export GOCACHE=${GOCACHE:-"$PWD/build/go-cache"}
    source dist/VELBUILD
    pkgdir="$srcdir/pkg"
    (
        cd build/distfiles
        awk 'NR % 2 { hash=$0; next } { print hash "  " $0 }' <<<"$sha512sums" | sha512sum -c --quiet -
    )
    tar -xzf build/distfiles/*-source.tar.gz -C "$srcdir"
    ln -s "$PWD"/build/distfiles/*.input "$srcdir/"
    (build)
    (package)
    managed="$pkgdir/home/root/.vellum/share/pallida"
    cmp build/arm64/Pallida/resources.rcc "$managed/resources.rcc"
    cmp build/arm64/Pallida/icon.png "$managed/icon.png"
    diff -qr --no-dereference build/runtime "$managed/runtime"
    unzip -q dist/Pallida-AppLoad.zip 'Pallida/licenses/*' -d "$srcdir"
    diff -qr "$srcdir/Pallida/licenses" "$managed/licenses"
)
python3 scripts/audit.py
python3 scripts/sources.py
cd dist
unzip -p Pallida-AppLoad.zip Pallida/licenses/notices/sources.json | cmp sources.json -
sha256sum -c SHA256SUMS
assets=(Pallida-AppLoad.zip Pallida-Linux-installer.zip Pallida-sources.tar versions.json sources.json VELBUILD RESOURCE-AUDIT.md)
sha256sum "${assets[@]}" > RELEASE-SHA256SUMS
