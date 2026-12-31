<p align="center"><img src="ui/fox.svg" width="80" alt=""></p>
<h1 align="center">Pallida</h1>
<p align="center">Read the web on your reMarkable Paper Pro and save pages to My files.</p>
<p align="center">
  <a href="https://github.com/soulctcher/Pallida/releases"><strong>Downloads</strong></a> ·
  <a href="docs/install.md">Install or upgrade</a> ·
  <a href="docs/using-pallida.md">User guide</a> ·
  <a href="docs/install.md#troubleshooting">Troubleshooting</a> ·
  <a href="CHANGELOG.md">Changelog</a>
</p>

<p align="center">
  <a href="docs/images/reading.png"><img src="docs/images/reading.png" width="300" alt="Pallida tabs and toolbar above the illustrated title page of The Tale of Mr. Tod"></a>
  <a href="docs/images/save-as-pdf.png"><img src="docs/images/save-as-pdf.png" width="300" alt="Save as PDF offers the visible area or the whole page, with Pallida PDFs as the destination"></a>
</p>

<p align="center"><em>Pallida in the AppLoad emulator, reading Beatrix Potter’s <a href="https://www.gutenberg.org/ebooks/19805">The Tale of Mr. Tod</a>.</em></p>

Sign in to a site, read an illustrated book in full screen, then save a page as a PDF to mark up later. Everything runs on the tablet. After setup, you can leave your computer behind.

## Get started

**Original Paper Pro only.** Pallida has run on hardware with firmware **3.29.1.0**. Support for other firmware versions is unconfirmed. [GitHub Releases](https://github.com/soulctcher/Pallida/releases) requires repository access. Pallida is not yet listed in Vellum or reManager. See the [catalog preview](docs/catalog.md).

> **Back up your tablet first.** Enabling [Developer Mode](https://developer.remarkable.com/documentation/developer-mode) performs a factory reset. If it’s already enabled, leave it on.

For a fresh install with XOVI and AppLoad, get **`Pallida-AppLoad.zip`** from [Releases](https://github.com/soulctcher/Pallida/releases) starting with 0.6.2. This one ZIP includes the complete app. If you already have Pallida, follow the [upgrade instructions](docs/install.md#updates-and-backups).

1. [Extract the ZIP on the tablet](docs/install.md#place-the-appload-folder) to preserve Linux permissions and symbolic links. Place the whole `Pallida/` folder in `~/xovi/exthome/appload/`.
2. Reload apps in AppLoad and open **Pallida**. A fresh installation opens a local New Tab. Wait for the toolbar to become active.
3. Tap the address bar to enter an HTTPS address or search with Google. Choose a different provider in **Settings → Search**. To start there next time, choose **Menu → Settings → Home → Use Current Page → Save**.

## Reading on e-ink

- **Use a finger or the Marker.** Pallida ignores touch while the pen is near the display. Move it away to scroll with a finger.
- **Stop a slow page.** The address bar shows an hourglass during loading. Tap the × in place of Reload to stop, then tap Reload to try again.
- **See more of the page.** In the menu, tap the **Full Screen** icon beside **Zoom** for the full 1620 × 2160 portrait resolution. Hold still on the page for a second and lift to bring the toolbar back.
- **Find a passage.** Choose **Menu → Find in Page** to highlight matches. Use **Zoom** to resize text or tap the percentage to reset it.
- **Check the connection.** Tap the shield beside the address for site information, certificate details and privacy controls.
- **Keep a copy.** Choose **Menu → Save as PDF** and pick **Visible area** or **Whole page**. Find it under **My files → Pallida PDFs**.
- **Pick up where you left off.** Save a bookmark with the star. Use **Bookmarks** to organize pages into folders and search by name, address or tag. The [user guide](docs/using-pallida.md) covers tabs, private browsing, passwords, downloads and clearing site data.

Pallida is silent and reduces animation. Page updates can lag on e-ink. JavaScript runs in the browser, but sites that require WebGL, permission prompts or desktop file pickers may fail.

**Anyone who can open Pallida can use saved logins.** Set a tablet passcode. Saved PDFs can sync even during private browsing. Install browser security updates manually.

## Project

With thanks to Mozilla and its contributors for the open source browser technology behind Pallida.

Pallida is not officially associated with Mozilla or its products.

Mozilla and Firefox are trademarks of Mozilla.org in the U.S. and other countries.

Pallida by Erik Winblad. Development assistance from Codex and GPT-6.3 Astra.

The name comes from the pale fox, [*Vulpes pallida*](https://www.thewildlifediaries.com/types-of-foxes-and-where-to-see-them-in-the-wild/). This project is independent of reMarkable.

Pallida’s original source code is licensed under the [Mozilla Public License 2.0](LICENSE). The browser and its emoji font, [Debian libraries and DejaVu fonts](https://deb.debian.org/), [Go](licenses/go/LICENSE) and [Gorilla WebSocket](THIRD_PARTY_LICENSE) retain their respective licenses. Read the offline notices in `Pallida/licenses/notices/` or the installer’s `LICENSES/` folder. Each release includes [source downloads](docs/install.md#source-code-and-notices).

Starting with 0.6.3, Pallida can read the tablet’s system fonts, including Noto and EB Garamond where available. These fonts stay on the tablet. The [installation guide](docs/install.md#fonts) explains which fonts the download includes.
