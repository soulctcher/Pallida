#!/usr/bin/env bash
# SPDX-License-Identifier: MPL-2.0
# Install only into the packaged runtime or a local, disposable browser copy.
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-}" in
    runtime) dest=build/runtime/pallida ;;
    desktop)
        dest=build/integration/ff
        if [[ ! -e $dest ]]; then
            src=${FIREFOX_DIR:-/usr/lib/firefox}
            test -f "$src/omni.ja"
            mkdir -p "$dest"
            cp -a --reflink=auto "$src/." "$dest/"
        fi
        ;;
    *) exit 2 ;;
esac
test -f "$dest/omni.ja"
# Distribution packages sometimes link configuration directories into /etc.
# Refuse to write through those links in either build target.
for dir in "$dest" "$dest/defaults" "$dest/defaults/pref" "$dest/distribution"; do
    [[ ! -L "$dir" ]] || { echo "Refusing linked browser directory $dir" >&2; exit 1; }
done
python3 scripts/identity.py "$dest"
install -Dm644 firefox/pallida.js "$dest/defaults/pref/pallida.js"
tmp=$(mktemp "$dest/pallida.cfg.XXXXXX")
trap 'rm -f -- "$tmp"' EXIT
sed -e '/@include bookmarks/r firefox/bookmarks.js' \
    -e '/@include page-tools/r firefox/page-tools.js' \
    firefox/pallida.cfg > "$tmp"
chmod 0644 "$tmp"
mv -fT "$tmp" "$dest/pallida.cfg"
trap - EXIT
install -Dm644 firefox/policies.json "$dest/distribution/policies.json"
