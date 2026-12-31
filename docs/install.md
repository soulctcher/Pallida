# Install or upgrade Pallida

**Back up your documents before enabling [Developer Mode](https://developer.remarkable.com/documentation/developer-mode). It performs a factory reset.** If Developer Mode is already enabled, keep it enabled. The Pallida installer does not change firmware or restart the tablet interface.

## Before you start

- Use the original reMarkable Paper Pro (ARM64). Pallida has run on firmware **3.29.1.0**. Check compatibility with your firmware before installing.
- Set up [XOVI](https://github.com/asivery/xovi) and [AppLoad](https://github.com/asivery/rm-appload) for your firmware. Confirm that AppLoad opens.
- Use a Linux computer with Bash, OpenSSH, gzip and coreutils. Connect once with `ssh TABLET_ALIAS`, replacing `TABLET_ALIAS` with your SSH alias or `root@TABLET_ADDRESS`. Verify the tablet’s host key and log out. Keep your credentials private.
- Allow roughly 380 MiB for the browser, plus the compressed upload, working space and a copy of your current profile on upgrades. Old backups occupy additional space.
- If Vellum already owns the installation, use its update mechanism. Never mix a package manager upgrade with the manual installer.

## Get the files

Use a trusted build. A checksum verifies file integrity. It cannot authenticate an installer downloaded from an untrusted location.

Extract `Pallida-install.zip` into a new directory on your computer. Keep `Pallida.tar.gz` compressed. The GitHub source archives do not contain the browser.

Open `LICENSES/README.txt` in the extracted folder for the application, browser, library and font notices. The license pages and texts are available offline.

## Install from your computer

Quit Pallida or PaperFox, leave the tablet awake and open a terminal in the directory containing `install.sh`. Replace `TABLET_ALIAS` in each command with the same target you used above.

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

The bundled browser cannot update itself. Use the same steps with a newer trusted build for security fixes. Upgrades keep your profile and settings, and save the previous app, runtime, profile and any existing settings under `previous.XXXXXX`.

- AppLoad files live at `/home/root/xovi/exthome/appload/Pallida`.
- The private directory `/home/root/.local/share/Pallida` holds `home`, `interface.json`, `runtime`, `profile` and backups. Downloads live in `profile/browser/downloads`.
- **Protect the profile and every backup.** They can contain active sessions, logins and browsing data. Clearing data in the current browser leaves older backups intact.

## Troubleshooting

- **Host key or connection error.** Check the SSH target and verify the key directly with the tablet. Keep host key checking enabled.
- **Installation check failed.** Follow the message and repeat `--check`. The installer checks the architecture, model, user, AppLoad directory, tools, service, package ownership and available space. It also starts the staged browser with `--version` during installation to check the firmware’s systemd isolation features before switching files.
- **The app is missing.** Verify that XOVI is running after a reboot and reload AppLoad. After a firmware change, check that XOVI and AppLoad support the new version.
- **A page hangs.** Tap **Stop** in the Reload position or press **Esc**, then try Reload. If the page still hangs, close Pallida and wait a few seconds. After changing networks, reopening refreshes DNS. If necessary, check `systemctl status pallida-browser.service` over SSH. To stop just the browser use `systemctl stop pallida-browser.service`, then close its window with **×**.

## Disable or roll back

With Pallida closed and the browser service inactive, move the Pallida AppLoad directory outside the launcher folder to disable a manual installation. Leave the private directory in place to keep your data.

For rollback, use the exact backup directory printed by the installer. First move the current app, runtime, profile and settings to a new private recovery directory. Restore the saved app to AppLoad and the matching runtime, profile and settings to the private directory. Preserve ownership and permissions. Keep the newer profile separately. Never force an older browser to open a newer profile. Reload AppLoad and check the version in About.
