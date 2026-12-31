# Install or upgrade Pallida

**Back up your documents before enabling [Developer Mode](https://developer.remarkable.com/documentation/developer-mode). It performs a factory reset.** If Developer Mode is already enabled, keep it enabled. The Pallida installer does not change firmware or restart the tablet interface.

## Before you start

- Use the original reMarkable Paper Pro (ARM64). Pallida has run on firmware **3.29.1.0**. Check compatibility with your firmware before installing.
- Set up [XOVI](https://github.com/asivery/xovi) and [AppLoad](https://github.com/asivery/rm-appload) for your firmware. Confirm that AppLoad opens.
- Set up SSH and verify the tablet’s host key. Replace `TABLET_ALIAS` in the examples with your SSH alias or `root@TABLET_ADDRESS`. Keep credentials private.
- Allow at least 600 MiB free on the tablet for the archive, the extracted app and working space. Upgrades need additional room for a copy of your profile. Existing backups occupy space too.
- If Vellum owns your installation, use its update mechanism. Never mix a package manager upgrade with a manual installation.

## Choose a download

Open [Releases](https://github.com/soulctcher/Pallida/releases) with an account that has repository access. Get **one** of the following files and `RELEASE-SHA256SUMS` from the same version. The automatic GitHub source archives and the two Vellum build inputs are for development. Pallida is not yet in the reManager catalog.

| Download | When to use it |
| --- | --- |
| `Pallida-AppLoad-arm64.tar.gz` | Fresh manual install. Contains the complete `Pallida/` folder, including the browser. |
| `Pallida-install.zip` | Recommended for upgrades. Includes the same archive and a Linux installer with device checks and backups. |

Compare the SHA-256 digest of your download with its line in `RELEASE-SHA256SUMS`. Stop if they differ. On Linux you can run `sha256sum -c --ignore-missing RELEASE-SHA256SUMS` in a new directory containing just the two downloads. A checksum detects file damage. Always use a trusted source.

## Place the AppLoad folder

For a **fresh install only**, extract the tarball on the tablet or use a tool that preserves Linux executable bits and symbolic links. Keep the entire folder together. Its manifest must end up at `/home/root/xovi/exthome/appload/Pallida/manifest.json`. Never merge a new folder into an existing installation.

From a computer with OpenSSH, the command below streams the archive into a staging folder outside AppLoad. It checks the paths before moving the app into place.

```sh
ssh -T TABLET_ALIAS 'set -eu
test "$(uname -m)" = aarch64
grep -qi Ferrari /sys/firmware/devicetree/base/model
apps=/home/root/xovi/exthome/appload
test -d "$apps"
test ! -e "$apps/Pallida" && test ! -L "$apps/Pallida" || exit 1
test ! -e "$apps/PaperFox"
test ! -e /home/root/.vellum/share/pallida/manifest.json
stage=$(mktemp -d /home/root/pallida-incoming.XXXXXX)
umask 022
tar -xzf - -C "$stage"
test -s "$stage/Pallida/manifest.json"
test -x "$stage/Pallida/backend/entry"
test -x "$stage/Pallida/runtime/pallida/pallida-bin"
mv "$stage/Pallida" "$apps/Pallida"
rmdir "$stage"' < Pallida-AppLoad-arm64.tar.gz
```

Reload AppLoad and open **Pallida**. The first launch creates the private profile outside the app folder. An interrupted extraction leaves a staging folder outside AppLoad.

## Install from your computer

Use Linux with Bash, OpenSSH, gzip and coreutils. Extract `Pallida-install.zip` into a new directory on your computer. Keep the enclosed tarball compressed.

Quit Pallida or any earlier version, leave the tablet awake and open a terminal in the directory containing `install.sh`. Replace `TABLET_ALIAS` in each command with the same target you used above.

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
- **The app is missing.** Verify that XOVI is running after a reboot and reload AppLoad. After a firmware change, check that XOVI and AppLoad support the new version.
- **A page hangs.** Tap **Stop** in the Reload position or press **Esc**, then try Reload. If the page still hangs, close Pallida and wait a few seconds. After changing networks, reopening refreshes DNS. If necessary, check `systemctl status pallida-browser.service` over SSH. To stop just the browser use `systemctl stop pallida-browser.service`, then close its window with **×**.

## Disable or roll back

With Pallida closed and the browser service inactive, move the Pallida AppLoad directory outside the launcher folder to disable a manual installation. Leave the private directory in place to keep your data.

For rollback, use the exact backup directory printed by the installer. First move the current app, profile and settings to a new private recovery directory. Restore the saved `Pallida/` folder to AppLoad and the matching profile and settings to the private directory. For backups made from versions before 0.6.0, also restore the separate `runtime/` directory beside `profile/`. Preserve ownership and permissions. Keep the newer profile separately. Never force an older browser to open a newer profile. Reload AppLoad and check the version in About.

## Source code and notices

For versions from 0.6.2, the candidate Vellum recipe uses two files. `Pallida-app-source.tar.gz` contains the application sources, the Go dependency and the launcher artwork. `Pallida-runtime-arm64.tar.gz` contains the prepared browser engine, libraries, fonts and offline notices. Both are tied to the release by SHA-512 in `VELBUILD`. Neither is a complete installation. See the [changelog](https://github.com/soulctcher/Pallida/blob/main/CHANGELOG.md) for changes between versions.

In [Releases](https://github.com/soulctcher/Pallida/releases), select the version shown in **Help → About Pallida**. The source code archive contains Pallida’s MPL 2.0 source, configuration and build scripts. Download `Pallida-sources.tar` from that same release for the browser source and Debian source packages, including packaging changes. `sources.json` identifies the source files and hashes. `versions.json` records the matching binary inputs.

From 0.6.1, `RESOURCE-AUDIT.md` describes which packaged browser resources were checked and which upstream names remain for compatibility, attribution or references to other products.

The AppLoad folder includes `licenses/notices/README.txt`. The same notices are available offline in the installer ZIP under `LICENSES/`. Each component retains its own license.
