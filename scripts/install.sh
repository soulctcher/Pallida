#!/usr/bin/env bash
# SPDX-License-Identifier: MPL-2.0
# Run next to Pallida-AppLoad-arm64.tar.gz and SHA256SUMS on the workstation.
set -euo pipefail
cd "$(dirname "$0")"
check_only=false
if [[ ${1:-} == --check ]]; then
    check_only=true
    shift
fi
if [[ $# -lt 1 || $# -gt 2 || ! $1 =~ ^[a-zA-Z0-9][a-zA-Z0-9._@-]*$ ]]; then
    echo 'Usage: bash install.sh [--check] SSH_ALIAS [https://reader.example.org/]' >&2
    exit 2
fi
target=$1
home=${2:-}
if [[ -n $home && (! $home =~ ^https://[a-zA-Z0-9._:-]+(/[a-zA-Z0-9._~/-]*)?$ || ${#home} -gt 2048) ]]; then
    echo 'Provide a plain HTTPS home address without credentials, query strings, or fragments.' >&2
    exit 2
fi
hash=(sha256sum)
if ! command -v sha256sum >/dev/null; then hash=(shasum -a 256); fi
"${hash[@]}" -c SHA256SUMS
sha=$("${hash[@]}" Pallida-AppLoad-arm64.tar.gz | cut -d' ' -f1)
compressed=$(wc -c < Pallida-AppLoad-arm64.tar.gz)
expanded=$(gzip -dc Pallida-AppLoad-arm64.tar.gz | wc -c)
# Space for the upload, unpacked files and 64 MiB of headroom. The tablet
# adds the size of the profile backup when this is an upgrade.
required=$(( (compressed + expanded + 1023) / 1024 + 65536 ))
connect=(ssh -T -o StrictHostKeyChecking=yes -o UpdateHostKeys=no -o ForwardAgent=no
         -o ClearAllForwardings=yes -o ConnectTimeout=10 "$target")
echo "Checking the tablet before uploading anything..."
"${connect[@]}" "sh -s -- '$required'" <<'CHECK'
set -eu
stop() { echo "$1" >&2; exit 1; }
app=/home/root/xovi/exthome/appload/Pallida
base=/home/root/.local/share/Pallida
test "$(id -u)" = 0 || stop "Use the tablet's root SSH login."
test "$(uname -m)" = aarch64 || stop "Pallida requires an ARM64 Paper Pro."
grep -qi Ferrari /sys/firmware/devicetree/base/model || stop "This build targets the original Paper Pro."
test "$(id -u nobody)" = 65534 || stop "This firmware lacks the required nobody account."
test -d "${app%/*}" || stop "Install XOVI and AppLoad first."
for tool in systemd-run systemctl sha256sum tar; do
    command -v "$tool" >/dev/null || stop "Missing tablet command $tool."
done
if systemctl is-active --quiet pallida-browser.service paperfox-browser.service; then
    stop "Close Pallida or any earlier version, wait a few seconds, and retry."
fi
id=net.soulctcher.pallida
if [ -e "${app%/*}/PaperFox" ]; then
    if [ -e "$app" ] || [ -e "$base" ]; then
        stop "Two browser installations found. Keep both profiles intact and resolve the conflict before installing."
    fi
    app=${app%/*}/PaperFox
    base=${base%/*}/PaperFox
    id=net.soulctcher.paperfox
    test -d "$base/profile" && test -d "$base/runtime" && test ! -e "$base/PaperFox" ||
        stop "Incomplete earlier installation. Check the original profile and backup first."
    echo "Found an earlier installation. The installer will copy its profile and keep the original for rollback."
fi
test ! -L "$base" && test ! -L "$base/profile" || stop "Refusing a linked data directory."
test ! -e /home/root/.vellum/share/pallida/manifest.json ||
    stop "A package manager owns Pallida files. Update through Vellum or reManager."
if [ -e "$app" ] || [ -L "$app" ] || [ -e "$base/runtime" ]; then
    manager=/home/root/.vellum/bin/vellum
    if [ ! -x "$manager" ]; then manager=$(command -v vellum || true); fi
    if [ -n "$manager" ]; then
        for file in /home/root/.vellum/share/pallida/manifest.json "$app/manifest.json" "$app/runtime/pallida/pallida" "$base/runtime/pallida/pallida" "$base/runtime/firefox/firefox"; do
            if "$manager" info --who-owns "$file" >/dev/null 2>&1; then
                stop "A package manager owns Pallida files. Update through Vellum or reManager."
            fi
        done
    fi
fi
test ! -L "$app" || stop "Refusing a linked AppLoad directory."
required=$1
if [ -e "$app" ]; then
    grep -Fq "\"$id\"" "$app/manifest.json" || stop "An unrelated app occupies the installation directory."
    if [ -d "$base/profile" ]; then
        backup=$(du -sk "$base/profile") || stop "Cannot measure the profile backup."
        required=$((required + ${backup%%[!0-9]*}))
    fi
fi
free=$(df -Pk /home | awk 'END { print $4 }')
case "$free" in ''|*[!0-9]*) stop "Cannot measure free space on /home." ;; esac
echo "Free on /home: $((free / 1024)) MiB. Required: $(((required + 1023) / 1024)) MiB."
test "$free" -ge "$required" || stop "Free more space on the tablet and retry."
CHECK
if "$check_only"; then
    echo "Checks passed. Nothing was uploaded or installed."
    exit 0
fi
echo "Uploading Pallida. Keep the tablet awake and Pallida closed."
# Upload only into a new, root-private directory. Check it again just before
# switching. An interrupted upload is never in the AppLoad search path.
stage=$("${connect[@]}" 'set -eu; umask 077; cd /home/root; mkdir -p .local/share; mktemp -d .local/share/pallida-incoming.XXXXXX')
[[ $stage =~ ^\.local/share/pallida-incoming\.[a-zA-Z0-9]+$ ]]
"${connect[@]}" "umask 077; cat > /home/root/$stage/package.tgz" < Pallida-AppLoad-arm64.tar.gz
"${connect[@]}" "sh -s -- '$stage' '$sha' '$home'" <<'REMOTE'
set -eu
umask 077
base=/home/root/.local/share/Pallida
stage=/home/root/$1
app=/home/root/xovi/exthome/appload/Pallida
cd "$stage"
echo "$2  package.tgz" | sha256sum -c -
umask 022
tar -xzf package.tgz
umask 077
test -x Pallida/backend/entry
test -f Pallida/resources.rcc
test -s Pallida/LICENSE
test -x Pallida/runtime/pallida/pallida
test -x Pallida/runtime/pallida/pallida-bin
test -s Pallida/runtime/pallida/browser/application.ini
test -s Pallida/runtime/pallida/pallida.cfg
test -s Pallida/runtime/pallida/defaults/pref/pallida.js
test -s Pallida/runtime/pallida/distribution/policies.json
grep -q '"net.soulctcher.pallida"' Pallida/manifest.json
test ! -L "$app" && test ! -L "$base" && test ! -L "$base/profile"
test ! -e /home/root/.vellum/share/pallida/manifest.json
if [ -e "$app" ]; then grep -q '"net.soulctcher.pallida"' "$app/manifest.json"; fi
identity=$(systemd-run --wait --collect --pipe -p "RootDirectory=$stage/Pallida/runtime" -p User=nobody \
   -p BindReadOnlyPaths=-/usr/share/fonts:/usr/share/firmware-fonts:norbind \
   -p NoNewPrivileges=yes -p PrivateDevices=yes -p PrivateTmp=yes -p ProtectSystem=strict \
   -p MountAPIVFS=yes -p MemoryMax=900M -p BindReadOnlyPaths=/etc/resolv.conf:/etc/resolv.conf \
   /pallida/pallida -app /pallida/browser/application.ini --version)
version=$(sed -n 's/^Version=//p' Pallida/runtime/pallida/browser/application.ini)
if [ -z "$version" ] || [ "$identity" != "Pallida $version" ]; then
    echo "The bundled browser did not start as Pallida. Installation stopped." >&2
    exit 1
fi
if systemctl is-active --quiet pallida-browser.service paperfox-browser.service; then
    echo "The browser is running. Leave it closed during installation." >&2
    exit 1
fi
copy_data() {
    cp -a "$1/profile" "$2/profile"
    for file in home interface.json; do
        if [ -f "$1/$file" ]; then cp -p "$1/$file" "$2/$file"; fi
    done
}
finish() {
    rm -f package.tgz
    rmdir "$stage"
    echo "Installed. Reload apps in AppLoad, then open Pallida."
}
home_override=$3
if [ -n "$3" ]; then printf '%s\n' "$3" > new-home; fi
oldapp=${app%/*}/PaperFox
oldbase=${base%/*}/PaperFox
if [ -d "$oldapp" ]; then
    test ! -e "$base" && test ! -e "$app" && test ! -e "$oldbase/PaperFox" || exit 1
    grep -Fq '"net.soulctcher.paperfox"' "$oldapp/manifest.json"
    mkdir data
    copy_data "$oldbase" data
    if [ -f new-home ]; then mv new-home data/home; fi
    # Keep the old app with its original profile, outside AppLoad. Expose
    # the new launcher only after the private directory is in place.
    undo_migration() {
        if [ -d "$base" ] && [ ! -d data ]; then mv "$base" data; fi
        if [ -d "$oldbase/PaperFox" ]; then mv "$oldbase/PaperFox" "$oldapp"; fi
    }
    trap undo_migration EXIT
    mv "$oldapp" "$oldbase/PaperFox"
    mv data "$base"
    mv Pallida "$app"
    trap - EXIT
    echo "Previous version and profile saved in $oldbase"
    finish
    exit 0
fi
mkdir -p "$base"
if [ ! -d "$base/profile" ]; then mkdir "$base/profile"; chown 65534:65534 "$base/profile"; fi
prev=$(mktemp -d "$base/previous.XXXXXX")
if [ -d "$app" ]; then
    # Keep a pre-upgrade profile in case the browser changes its file format.
    copy_data "$base" "$prev"
    mv "$app" "$prev/Pallida"
elif [ -n "$home_override" ] && [ -f "$base/home" ]; then
    cp -p "$base/home" "$prev/home"
fi
recover() {
    if [ -d "$prev/runtime" ]; then
        mv "$prev/runtime" "$base/runtime"
    fi
    if [ -d "$prev/Pallida" ]; then mv "$prev/Pallida" "$app"; fi
    if [ -f "$prev/home" ]; then
        cp -p "$prev/home" "$base/home"
    elif [ -n "$home_override" ] && [ ! -f new-home ] && [ -f "$base/home" ]; then
        mv "$base/home" new-home
    fi
}
trap recover EXIT
if [ -d "$base/runtime" ]; then mv "$base/runtime" "$prev/runtime"; fi
if [ -f new-home ]; then mv new-home "$base/home"; fi
mv Pallida "$app"
trap - EXIT
if [ -d "$prev/Pallida" ]; then
    echo "Previous version and profile saved in $prev"
elif ! rmdir "$prev"; then
    echo "Previous files saved in $prev"
fi
finish
REMOTE
