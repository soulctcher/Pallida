#!/usr/bin/env bash
# SPDX-License-Identifier: MPL-2.0
set -euo pipefail
cd "$(dirname "$0")/.."
arch=${1:-arm64}
case "$arch" in amd64|arm64) ;; *) exit 2;; esac
out="build/$arch/Pallida"
mkdir -p "$out/backend"
export GOCACHE=${GOCACHE:-"$PWD/build/go-cache"}
CGO_ENABLED=0 GOOS=linux GOARCH="$arch" go build -trimpath -ldflags="-s -w" -o "$out/backend/entry" ./backend
cp manifest.json "$out/"
cp LICENSE THIRD_PARTY_LICENSE "$out/"
mkdir -p "$out/licenses/go"
cp licenses/go/LICENSE licenses/go/PATENTS "$out/licenses/go/"
# AppLoad looks for this exact filename. Its Qt Image loader detects SVG
# content, so the launcher can use the same artwork as the browser.
install -m644 ui/fox.svg "$out/icon.png"
cat > build/resources.qrc <<'QRC'
<RCC><qresource>
<file alias="ui/AppLoadMain.qml">../ui/AppLoadMain.qml</file>
<file alias="ui/AddressSuggestions.qml">../ui/AddressSuggestions.qml</file>
<file alias="ui/BookmarkIcon.qml">../ui/BookmarkIcon.qml</file>
<file alias="ui/FindBar.qml">../ui/FindBar.qml</file>
<file alias="ui/TimingBar.qml">../ui/TimingBar.qml</file>
<file alias="ui/LogPage.qml">../ui/LogPage.qml</file>
<file alias="ui/Preferences.qml">../ui/Preferences.qml</file>
<file alias="ui/Browser.qml">../ui/Browser.qml</file>
<file alias="ui/NativePage.qml">../ui/NativePage.qml</file>
<file alias="ui/SceneDifference.qml">../ui/SceneDifference.qml</file>
<file alias="ui/Panels.qml">../ui/Panels.qml</file>
<file alias="ui/Navigation.qml">../ui/Navigation.qml</file>
<file alias="ui/Customize.qml">../ui/Customize.qml</file>
<file alias="ui/TabletLibrary.qml">../ui/TabletLibrary.qml</file>
<file alias="ui/ControlKey.qml">../ui/ControlKey.qml</file>
<file alias="ui/Keyboard.qml">../ui/Keyboard.qml</file>
<file alias="ui/PenInput.qml">../ui/PenInput.qml</file>
<file alias="ui/PageTouch.qml">../ui/PageTouch.qml</file>
<file alias="ui/fox.svg">../ui/fox.svg</file>
</qresource></RCC>
QRC
# File modification times differ between a checkout and the source archive.
SOURCE_DATE_EPOCH=1 "$(qmake6 -query QT_HOST_LIBEXECS)/rcc" \
    --binary --format-version 2 --no-compress build/resources.qrc -o "$out/resources.rcc"
