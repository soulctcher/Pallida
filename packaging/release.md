## [Download Pallida-AppLoad.zip](https://github.com/soulctcher/Pallida/releases/download/@TAG@/Pallida-AppLoad.zip)

**For a fresh installation, this is the only download you need.** The ZIP contains one `Pallida/` folder with the browser, interface, libraries, fallback fonts and licenses. Pallida reads additional fonts from the tablet when available.

Use the **original reMarkable Paper Pro** with XOVI and AppLoad. Tested on firmware 3.29.1.0. Back up your documents before enabling Developer Mode. Enabling it resets the tablet.

1. Extract the ZIP on the tablet to preserve Linux file permissions and symbolic links.
2. Place the entire `Pallida/` folder in `~/xovi/exthome/appload/`.
3. Reload apps in AppLoad and open **Pallida**.

[Step-by-step installation guide](https://github.com/soulctcher/Pallida/blob/@TAG@/docs/install.md#place-the-appload-folder) · [User guide](https://github.com/soulctcher/Pallida/blob/@TAG@/docs/using-pallida.md)

**Already installed?** Quit Pallida and [follow the upgrade instructions](https://github.com/soulctcher/Pallida/blob/@TAG@/docs/install.md#updates-and-backups). The optional [Linux installer](https://github.com/soulctcher/Pallida/releases/download/@TAG@/Pallida-Linux-installer.zip) includes the app, device checks and upgrade backups. Never merge two app folders.

<details>
<summary>Verify the AppLoad ZIP</summary>

The SHA-256 checksum of `Pallida-AppLoad.zip` is `@APP_SHA256@`. Checksums for all uploaded files are in `RELEASE-SHA256SUMS`.

</details>

## Changes in Pallida @TAG@

@CHANGES@

<details>
<summary>Vellum, source code and verification files</summary>

`VELBUILD` is a candidate recipe for registry maintainers. It builds the interface and Go backend from `Pallida-app-source.tar.gz` and uses the prepared `Pallida-runtime-arm64.tar.gz` for the browser engine, libraries and notices. Neither archive is a standalone app. This release does not add Pallida to reManager or Vellum.

The GitHub source archives contain Pallida and its modifications under MPL 2.0. `Pallida-sources.tar` contains the corresponding upstream browser and Debian sources. `versions.json` lists binary inputs and `sources.json` lists source packages and hashes. See `RESOURCE-AUDIT.md` for the scope and limits of the resource review.

</details>
