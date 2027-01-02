<p align="center"><img src="ui/fox.svg" width="80" alt=""></p>
<h1 align="center">Pallida</h1>
<p align="center">Read the web on your reMarkable Paper Pro and save pages to My files.</p>
<p align="center">
  <a href="https://github.com/soulctcher/Pallida/releases/download/v0.8.0-beta.1/Pallida-AppLoad.zip"><strong>Download v0.8.0-beta.1 (ZIP)</strong></a> ·
  <a href="https://github.com/soulctcher/Pallida/releases/latest">Stable&nbsp;release</a>
</p>
<p align="center">
  <a href="docs/install.md">Install or upgrade</a> ·
  <a href="docs/using-pallida.md">User guide</a> ·
  <a href="docs/install.md#troubleshooting">Troubleshooting</a> ·
  <a href="CHANGELOG.md">Changelog</a>
</p>

<p align="center">
  <a href="docs/images/reading.png"><img src="docs/images/reading.png" width="300" alt="Pallida tabs and toolbar above the illustrated title page of The Tale of Mr. Tod"></a>
  <a href="docs/images/save-as-pdf.png"><img src="docs/images/save-as-pdf.png" width="300" alt="Save as PDF in Paper mode offers Visible area with text, Visible area (image only) and Whole page"></a>
</p>

<p align="center"><em>Pallida in the AppLoad emulator, reading Beatrix Potter’s <a href="https://www.gutenberg.org/ebooks/19805">The Tale of Mr. Tod</a>.</em></p>

This beta introduces **Paper** mode, which draws text and images separately. Pinch to zoom, swipe across wide pages, and save selectable text to a PDF on supported pages.

## Get started

Pallida has been confirmed to run on the reMarkable Paper Pro with firmware **3.29.1.0**. Other models and firmware versions are unconfirmed.

> **Back up your tablet first.** Enabling [Developer Mode](https://developer.remarkable.com/documentation/developer-mode) performs a factory reset. If it’s already enabled, leave it on.

**Already using Pallida?** The beta replaces your installed app and uses the same profile. [Back up the app and your data](docs/install.md#updates-and-backups) so you can [restore your previous version](docs/install.md#disable-or-roll-back).

With [XOVI](https://github.com/asivery/xovi) and [AppLoad](https://github.com/asivery/rm-appload) installed, download the [beta ZIP](https://github.com/soulctcher/Pallida/releases/download/v0.8.0-beta.1/Pallida-AppLoad.zip). It contains everything Pallida needs.

1. [Extract the ZIP on the tablet](docs/install.md#place-the-appload-folder) to preserve Linux permissions and symbolic links. Place the whole `Pallida/` folder in `~/xovi/exthome/appload/`.
2. Reload apps in AppLoad and open **Pallida**. A fresh installation opens a local New Tab. Wait for the toolbar to become active.
3. Tap the address bar to enter an HTTPS address or search with Google. Use **Settings → Search** to choose a different provider and control local suggestions from bookmarks and history. Choose **Settings → Home and startup** to open your home page, the most recent page in regular history or a blank tab.

## Reading on e-ink

- **Use a finger or the Marker.** Pallida ignores touch while the pen is near the display. Move it away to scroll with a finger.
- **Use the Type Folio.** Press **Ctrl+M** to open the menu, move with the arrow keys and press **Enter** to choose an item. **Esc** backs out.
- **Stop a slow page.** The address bar shows an hourglass during loading. Tap the × in place of Reload to stop, then tap Reload to try again.
- **Change how pages look.** Pallida starts in **Paper** mode. If a page looks wrong, choose **Menu → Page rendering → Compatibility**.
- **Set the clock.** Choose **Settings → Appearance → Clock** to show 12-hour or 24-hour time in the status bar or turn the clock off.
- **Zoom and pan.** Spread two fingers to zoom in or pinch them together to zoom out. Swipe left or right to see the rest of a wide page or table.
- **See more of the page.** In the menu, tap the **Full Screen** icon beside **Zoom** for the full 1620 × 2160 portrait resolution by default. Hold still on the page for a second and lift to bring the toolbar back.
- **Find a passage.** Choose **Menu → Find in Page** to highlight matches. Use **Zoom** to resize text or tap the percentage to reset it.
- **Check the connection.** Tap the shield beside the address for site information, certificate details and privacy controls.
- **Keep a copy.** Choose **Menu → Save as PDF**. For selectable text, pick **Visible area with text** when available. **Visible area (image only)** saves a snapshot. **Whole page** uses the site’s print layout. Find your copy under **My files → Pallida PDFs** by default.
- **Pick up where you left off.** Save a bookmark with the star. Use **Bookmarks** to organize pages into folders and search by name, address or tag. The [user guide](docs/using-pallida.md) covers tabs, private browsing, passwords, downloads and clearing site data.

Pallida is silent and reduces animation. Page updates can lag on e-ink. JavaScript runs in the browser, but sites that require WebGL, permission prompts or desktop file pickers may fail.

**Anyone who can open Pallida can use saved logins.** Set a tablet passcode. Saved PDFs can sync even during private browsing. Install browser security updates manually.

## Project

With thanks to Mozilla and its contributors for the open source browser technology behind Pallida.

Pallida is not officially associated with Mozilla or its products.

Mozilla and Firefox are trademarks of Mozilla.org in the U.S. and other countries.

Pallida by Erik Winblad. Development assistance from Codex and GPT-6.3 Astra.

The name comes from the pale fox, [*Vulpes pallida*](https://www.thewildlifediaries.com/types-of-foxes-and-where-to-see-them-in-the-wild/). This project is independent of reMarkable.

Pallida’s original source code is licensed under the [Mozilla Public License 2.0](LICENSE). The browser and its emoji font, [Debian libraries and DejaVu fonts](https://deb.debian.org/), [Go](licenses/go/LICENSE) and [Gorilla WebSocket](THIRD_PARTY_LICENSE) retain their respective licenses. See the [source code and notices](docs/install.md#source-code-and-notices) or open `Pallida/licenses/notices/README.txt` in the ZIP.
