# Install or upgrade Pallida

**Back up your documents before enabling [Developer Mode](https://developer.remarkable.com/documentation/developer-mode). It performs a factory reset.** If Developer Mode is already enabled, keep it enabled. Installing the app does not change the firmware.

## Before you start

- Use the original reMarkable Paper Pro (ARM64). Pallida has been confirmed to run on the reMarkable Paper Pro with firmware **3.29.1.0**. Check compatibility with your firmware before installing.
- Set up [XOVI](https://github.com/asivery/xovi) and [AppLoad](https://github.com/asivery/rm-appload) for your firmware. Confirm that AppLoad opens.
- Set up SSH and verify the tablet’s host key. Replace `TABLET_ALIAS` in the examples with your SSH alias or `root@TABLET_ADDRESS`. Keep credentials private.
- Allow at least 600 MiB free on the tablet for the archive, the extracted app and working space. Upgrades need additional room for a copy of your profile. Existing backups occupy space too.

## Download the app

[Download Pallida v0.8.0-beta.1](https://github.com/soulctcher/Pallida/releases/download/v0.8.0-beta.1/Pallida-AppLoad.zip) for testing, or choose the [latest stable release](https://github.com/soulctcher/Pallida/releases/latest) for everyday use. Both use the filename `Pallida-AppLoad.zip`. Compare its SHA-256 checksum with the one in the matching [beta release notes](https://github.com/soulctcher/Pallida/releases/tag/v0.8.0-beta.1) before installing the beta. Stop if they differ.

**The beta uses the same app folder and profile as the stable version.** Keep the previous app and a matching copy of your data until you finish testing. The SSH steps below make that backup for you when upgrading.

## Place the AppLoad folder

1. Quit Pallida if it’s running. For an [upgrade](#updates-and-backups), back up your data first.
2. Transfer the intact ZIP to the tablet’s home directory with SFTP. Extract it on the tablet to keep file permissions and symbolic links intact.
3. Place the complete `Pallida/` folder in `~/xovi/exthome/appload/`. The manifest belongs at `~/xovi/exthome/appload/Pallida/manifest.json`. Never merge folders or extract over a running app.
4. Reload apps in AppLoad. Open **Pallida**, visit [Example Domain](https://example.org/) and check **Menu → Help → About Pallida**. For this beta, look for **0.8.0-beta.1**. After confirming the installation, you can delete the ZIP.

<details>
<summary>Install or upgrade over SSH</summary>

Connect with `ssh TABLET_ALIAS` as root. With the ZIP in `/home/root/`, run this block on the tablet. It checks the extracted app before moving it into AppLoad. On an upgrade, it also saves the previous app and a copy of your data in a private backup folder. Keep the printed path.

```sh
(
    set -eu
    apps="$HOME/xovi/exthome/appload"
    app="$apps/Pallida"
    data="$HOME/.local/share/Pallida"
    test "$(id -u)" = 0
    test "$(uname -m)" = aarch64
    grep -qi Ferrari /sys/firmware/devicetree/base/model
    test -d "$apps" && test ! -L "$app" || exit 1
    test ! -L "$data" && test ! -L "$data/profile" || exit 1
    test ! -e "$apps/PaperFox"
    if systemctl is-active --quiet pallida-browser.service; then
        echo "Quit Pallida and try again."
        exit 1
    fi
    stage=$(mktemp -d "$HOME/pallida-incoming.XXXXXX")
    umask 022
    unzip -q "$HOME/Pallida-AppLoad.zip" -d "$stage"
    grep -Fq '"net.soulctcher.pallida"' "$stage/Pallida/manifest.json"
    test -s "$stage/Pallida/resources.rcc"
    test -x "$stage/Pallida/backend/entry"
    test -x "$stage/Pallida/runtime/pallida/pallida-bin"
    test -L "$stage/Pallida/runtime/lib"
    umask 077
    if [ -e "$app" ]; then
        grep -Fq '"net.soulctcher.pallida"' "$app/manifest.json"
        backup=$(mktemp -d "$HOME/pallida-backup.XXXXXX")
        echo "Backup folder: $backup"
        for file in profile home interface.json; do
            if [ -e "$data/$file" ]; then
                cp -a "$data/$file" "$backup/"
            fi
        done
        if systemctl is-active --quiet pallida-browser.service; then exit 1; fi
        trap 'if [ ! -e "$app" ]; then mv "$backup/Pallida" "$app"; fi' EXIT
        mv "$app" "$backup/Pallida"
    fi
    mv "$stage/Pallida" "$app"
    trap - EXIT
    rmdir "$stage"
    echo "Pallida installed. Reload apps in AppLoad."
)
```

</details>

Pallida creates its private directory on first launch. New installations start on a local New Tab. Choose **Menu → Settings → Home and startup** to open your home page, the most recent page in regular browsing history or a blank tab.

## Updates and backups

The browser cannot update itself. Download the latest AppLoad ZIP for security updates. Use the [SSH instructions](#place-the-appload-folder) above or follow these steps manually.

1. Quit Pallida. Copy `~/.local/share/Pallida/` to a private backup. Leave the original data in place. It contains your profile, bookmarks, settings and downloads.
2. Move the existing `~/xovi/exthome/appload/Pallida/` outside AppLoad. Keep it with the matching backup.
3. Place the new folder in AppLoad. Reload apps and verify your settings and bookmarks. Keep the backup while testing the beta.

**Protect your backups.** They may contain saved passwords and active sessions. Clearing data in the browser does not clear backups.

## Troubleshooting

- **Host key or connection error.** Check the SSH target and verify the key directly with the tablet. Keep host key checking enabled.
- **The app is missing.** Check for `~/xovi/exthome/appload/Pallida/manifest.json`. If the app appears but fails to start after a desktop extraction, move the incomplete folder out of AppLoad and extract the original ZIP on the tablet. Verify that XOVI is running after a reboot and reload AppLoad. After a firmware change, check that XOVI and AppLoad support the new version.
- **A page hangs.** Tap **Stop** in the Reload position or press **Esc**, then try Reload. If the page still hangs, close Pallida and wait a few seconds. After changing networks, reopening refreshes DNS. If necessary, check `systemctl status pallida-browser.service` over SSH. To stop just the browser use `systemctl stop pallida-browser.service`, then close its window with **×**.

## Disable or roll back

With Pallida closed and the browser service inactive, move the Pallida AppLoad directory outside the launcher folder to disable a manual installation. Leave the private directory in place to keep your data.

To return to your previous version, find the matching backup. The SSH installer prints a path like `~/pallida-backup.XXXXXX`.

1. Quit Pallida and wait for `pallida-browser.service` to stop. Move the beta’s `~/xovi/exthome/appload/Pallida/` and `~/.local/share/Pallida/` into **separate** private recovery folders. Both directories have the same name.
2. Move the saved app folder from the backup to `~/xovi/exthome/appload/Pallida/`.
3. Restore the matching data to `~/.local/share/Pallida/`. For an SSH backup, create that directory with permissions `700` and copy back `profile/`, `home` and `interface.json` if present. Preserve ownership and permissions. For backups from before 0.6.0, also restore `runtime/` beside `profile/`.
4. Reload apps in AppLoad. Check the version in **Menu → Help → About Pallida** and verify your bookmarks.

The restored profile has the bookmarks, downloads and settings from the time of the backup. Keep the beta’s data separately for anything newer. Never force an older browser to open a newer profile.

## Fonts

Pallida reads the tablet’s system fonts in `/usr/share/fonts` through a read-only mount. It can use Noto Sans, Noto Sans Mono, EB Garamond and language-specific fonts when the firmware provides them. There’s nothing extra to install. You may see different line breaks after upgrading.

The download includes DejaVu Sans and Serif for additional characters and the browser’s emoji font. If the firmware font directory is missing, Pallida still starts with the bundled fonts. Some characters can appear as boxes when neither the available fonts nor the website provides them.

## Source code and notices

Open `Pallida/licenses/notices/README.txt` in the ZIP for the offline licenses and credits. The adjacent `sources.json` lists the upstream source downloads, versions and checksums for the browser and Debian packages. The packaged binary versions are recorded in `Pallida/runtime/versions.json`. Firmware fonts stay on the device.

To find Pallida’s source code, configuration and build scripts, select the tag matching **Menu → Help → About Pallida** in the [repository](https://github.com/soulctcher/Pallida/tags). GitHub also provides source archives on the release page.
