## Pallida @TAG@

@CHANGES@

See `RESOURCE-AUDIT.md` for the scope and limits of the resource review.

## Install Pallida

For the **original reMarkable Paper Pro** running 3.29.1.0 with XOVI and AppLoad. **Back up your documents before enabling Developer Mode. It resets the tablet.** If already enabled, leave it on.

Choose one download and verify it against `RELEASE-SHA256SUMS`.

- **Pallida-AppLoad-arm64.tar.gz** contains one complete `Pallida/` folder. For a fresh manual install, extract on the tablet and move the whole folder into `/home/root/xovi/exthome/appload/`. Preserve Linux links and executable permissions. Reload AppLoad.
- **Pallida-install.zip** includes the same files and a Linux installer with preflight checks and upgrade backups. Use this for an existing manual installation. Quit Pallida first. Never merge application folders.

Read the [installation and recovery guide](https://github.com/soulctcher/Pallida/blob/@TAG@/docs/install.md) before installing. Browser updates require a new package. Protect the tablet and backups with the same care as saved logins.

## Package and source files

`VELBUILD` is a candidate recipe for registry maintainers. It builds the interface and Go backend from `Pallida-app-source.tar.gz` and uses the prepared `Pallida-runtime-arm64.tar.gz` for the browser engine, libraries and notices. Neither archive is a standalone app. This release does not add Pallida to reManager or Vellum.

The GitHub source archives contain Pallida and its modifications under MPL 2.0. `Pallida-sources.tar` contains the corresponding upstream browser and Debian sources. `versions.json` lists binary inputs and `sources.json` lists source packages and hashes. These are optional downloads.
