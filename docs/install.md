# Install or upgrade Pallida

**Back up your documents before enabling [Developer Mode](https://developer.remarkable.com/documentation/developer-mode). It performs a factory reset.** If Developer Mode is already enabled, keep it enabled. The Pallida installer does not change firmware or restart the tablet interface.

## Before you start

- Use the original reMarkable Paper Pro (ARM64). Pallida has run on firmware **3.29.1.0**. Check compatibility with your firmware before installing.
- Set up [XOVI](https://github.com/asivery/xovi) and [AppLoad](https://github.com/asivery/rm-appload) for your firmware. Confirm that AppLoad opens.
- Set up SSH and verify the tablet’s host key. Replace `TABLET_ALIAS` in the examples with your SSH alias or `root@TABLET_ADDRESS`. Keep credentials private.
- Allow at least 600 MiB free on the tablet for the archive, the extracted app and working space. Upgrades need additional room for a copy of your profile. Existing backups occupy space too.
- If Vellum owns your installation, use its update mechanism. Never mix a package manager upgrade with a manual installation.

## Choose a download

For a fresh installation, download **Pallida-AppLoad.zip** from [Releases](https://github.com/soulctcher/Pallida/releases) starting with 0.6.2. This is the only file you need. Compare its SHA-256 checksum with the value in the release notes. Stop if the values differ.

For a manual **upgrade** or assisted installation from Linux, choose [Pallida-Linux-installer.zip](#install-from-your-computer) instead. It includes the same app plus device checks and upgrade backups. The source downloads and Vellum build inputs are for developers.

## Place the AppLoad folder

The ZIP contains one `Pallida/` folder. Its final location on the tablet is **`~/xovi/exthome/appload/Pallida/`**. When signed in as root, `~` means `/home/root`. The manifest must be at `/home/root/xovi/exthome/appload/Pallida/manifest.json`.

**Fresh installs only.** If an earlier version is present, use [Updates and backups](#updates-and-backups). Never merge application folders.

1. Extract **Pallida-AppLoad.zip** on the tablet so Linux permissions and symbolic links stay intact.
2. Move the whole `Pallida` folder into `/home/root/xovi/exthome/appload/`. Avoid an extra enclosing folder.
3. Reload apps in AppLoad and open **Pallida**. Once it works, you can delete the ZIP.

If you extract on a computer, both the extractor and the transfer tool must preserve executable permissions and symbolic links. When in doubt, transfer the intact ZIP and use the tablet's built-in unzip tool.

<details>
<summary>How to extract and place the folder on the tablet using SSH</summary>

Use SFTP to copy the intact ZIP to `/home/root/`. In an SSH session on the tablet, paste this block. It checks the device and destination, unpacks into a temporary folder and moves the complete app into AppLoad.

```sh
(
    set -eu
    apps="$HOME/xovi/exthome/appload"
    test -d "$apps"
    test "$(uname -m)" = aarch64
    grep -qi Ferrari /sys/firmware/devicetree/base/model
    test ! -e "$apps/Pallida" && test ! -L "$apps/Pallida" || exit 1
    test ! -e "$apps/PaperFox"
    test ! -e "$HOME/.vellum/share/pallida/manifest.json"
    stage=$(mktemp -d "$HOME/pallida-incoming.XXXXXX")
    umask 022
    unzip -q "$HOME/Pallida-AppLoad.zip" -d "$stage"
    test -s "$stage/Pallida/manifest.json"
    test -x "$stage/Pallida/backend/entry"
    test -x "$stage/Pallida/runtime/pallida/pallida-bin"
    test -L "$stage/Pallida/runtime/lib"
    mv "$stage/Pallida" "$apps/Pallida"
    rmdir "$stage"
    echo "Pallida installed. Reload apps in AppLoad."
)
```

</details>

Pallida creates its private data directory automatically on first launch.

## Install from your computer

Use Linux with Bash, OpenSSH, gzip and coreutils. Extract `Pallida-Linux-installer.zip` into a new directory on your computer. Keep the enclosed tarball compressed.

Quit Pallida or any earlier version, leave the tablet awake and open a terminal in the directory containing `install.sh`. Replace `TABLET_ALIAS` in each command with your SSH target.

1. Verify the files. Stop if any check fails.

   ```sh
   sha256sum -c SHA256SUMS
   ```

2. With the current installer, check the device without uploading anything. Read the result before continuing.

   ```sh
   bash install.sh --check TABLET_ALIAS
   ```

3. Install or upgrade. Keep Pallida closed until the installer finishes. On upgrades, save the printed backup path.

   ```sh
   bash install.sh TABLET_ALIAS
   ```

4. Reload AppLoad and open **Pallida**. Try [Example Domain](https://example.org/) and tap the star to bookmark it. Open **Menu → Help → About Pallida** to check the installed Pallida version.

To set the start page, use **Menu → Settings → Home**. You can also pass a plain HTTPS address as the last installer argument. Omit it on upgrades to keep your current setting. Never put credentials, tokens, queries or fragments in that argument. The default is a local New Tab. To return to it, choose **Restore Default → Save** in Home settings.

## Updates and backups

The bundled browser cannot update itself. For a manual installation, use the [Linux installer](#install-from-your-computer) with a newer release for security fixes, even if you originally placed the folder by hand. Upgrades keep your profile and settings, and save the previous app, runtime, profile and any existing settings under `previous.XXXXXX`.

- The complete app lives at `/home/root/xovi/exthome/appload/Pallida`. From version 0.6.0, the browser is in the app’s `runtime/` folder.
- The private directory `/home/root/.local/share/Pallida` holds `home`, `interface.json`, `profile` and backups. Downloads live in `profile/browser/downloads`.
- **Protect the profile and every backup.** They can contain active sessions, logins and browsing data. Clearing data in the current browser leaves older backups intact.

## Switching to Vellum

These steps apply once a compatible package is available. A manual installation and the candidate Vellum package use the same profile and launcher path.

1. Quit Pallida. Keep a private backup of `/home/root/.local/share/Pallida` outside that directory. Leave the original data in place.
2. Move the manual `Pallida` folder out of AppLoad. Keep it with the backup until you have checked your bookmarks and settings in the managed version.
3. Install through reManager or Vellum, then reload AppLoad. Use the package manager for future updates.

If you see **Manual app kept**, remove the package normally, move the manual folder as described above and retry. Normal package removal keeps the private directory. **Purge deletes the profile, downloads, settings and backups inside it** when the managed launcher link is active.

## Troubleshooting

- **Host key or connection error.** Check the SSH target and verify the key directly with the tablet. Keep host key checking enabled.
- **Installation check failed.** Follow the message and repeat `--check`. The installer checks the architecture, model, user, AppLoad directory, tools, service, package ownership and available space. It also starts the staged browser with `--version` during installation to check the firmware’s systemd isolation features before switching files.
- **The app is missing.** Check for `~/xovi/exthome/appload/Pallida/manifest.json`. If the app appears but fails to start after a desktop extraction, move the incomplete folder out of AppLoad and extract the original ZIP on the tablet. Verify that XOVI is running after a reboot and reload AppLoad. After a firmware change, check that XOVI and AppLoad support the new version.
- **A page hangs.** Tap **Stop** in the Reload position or press **Esc**, then try Reload. If the page still hangs, close Pallida and wait a few seconds. After changing networks, reopening refreshes DNS. If necessary, check `systemctl status pallida-browser.service` over SSH. To stop just the browser use `systemctl stop pallida-browser.service`, then close its window with **×**.

## Disable or roll back

With Pallida closed and the browser service inactive, move the Pallida AppLoad directory outside the launcher folder to disable a manual installation. Leave the private directory in place to keep your data.

For rollback, use the exact backup directory printed by the installer. First move the current app, profile and settings to a new private recovery directory. Restore the saved `Pallida/` folder to AppLoad and the matching profile and settings to the private directory. For backups made from versions before 0.6.0, also restore the separate `runtime/` directory beside `profile/`. Preserve ownership and permissions. Keep the newer profile separately. Never force an older browser to open a newer profile. Reload AppLoad and check the version in About.

## Fonts

Starting with 0.6.3, Pallida reads the tablet’s system fonts in `/usr/share/fonts` through a read-only mount. It can use Noto Sans, Noto Sans Mono, EB Garamond and language-specific fonts when the firmware provides them. There’s nothing extra to install. You may see different line breaks after upgrading.

The download includes DejaVu Sans and Serif for additional characters and the browser’s emoji font. If the firmware font directory is missing, Pallida still starts with the bundled fonts. Some characters can appear as boxes when neither the available fonts nor the website provides them.

## Source code and notices

For versions from 0.6.2, the candidate Vellum recipe uses two files. `Pallida-app-source.tar.gz` contains the application sources, the Go dependency and the launcher artwork. `Pallida-runtime-arm64.tar.gz` contains the prepared browser engine, libraries, fonts and offline notices. Both are tied to the release by SHA-512 in `VELBUILD`. Neither is a complete installation. See the [changelog](https://github.com/soulctcher/Pallida/blob/main/CHANGELOG.md) for changes between versions.

In [Releases](https://github.com/soulctcher/Pallida/releases), select the version shown in **Help → About Pallida**. The source code archive contains Pallida’s MPL 2.0 source, configuration and build scripts. Download `Pallida-sources.tar` from that same release for the browser source and Debian source packages, including packaging changes. `sources.json` identifies the source files and hashes. `versions.json` records the matching binary inputs.

From 0.6.1, `RESOURCE-AUDIT.md` describes which packaged browser resources were checked and which upstream names remain for compatibility, attribution or references to other products.

The AppLoad folder includes `licenses/notices/README.txt`. The same notices are available offline in the installer ZIP under `LICENSES/`. Each component retains its own license. Firmware fonts stay on the device and are excluded from both the downloads and the source archives.

Version 0.6.3 removes the Debian Liberation font package and its source files. The built-in PDF viewer has its own font resources, including a separate `LICENSE_LIBERATION` notice. Those resources and notices remain together.
