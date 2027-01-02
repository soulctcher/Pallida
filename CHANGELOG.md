# Pallida changes

## 0.8.0-beta.1

### New features

- **Paper** is the new default. It draws text and images separately. If a site looks wrong, choose **Menu → Page rendering → Compatibility** to redraw it using the browser’s original image. You can switch back without reloading the site.
- Pinch or spread two fingers to zoom. Swipe sideways to pan a wide page, table or scrollable section.
- Open the menu with the menu button or **Ctrl+M** on the Type Folio. Below **Zoom**, choose **Image quality** and **Render resolution**. Choose a preset or set a custom JPEG quality from 1% to 100%. Each resolution lists its pixel dimensions.
- Hold a PDF link and choose **Save PDF to My files…**. Confirm the destination to save the original document without keeping a second copy in Downloads.
- In **Save as PDF**, choose **Visible area with text** to search and highlight text on supported Paper pages. **Visible area (image only)** saves a snapshot. **Whole page** uses the site’s print layout.
- In **Settings → Home and startup**, choose your home page, your most recent regular page or a blank tab. The Home button keeps its own address.
- The status bar shows page activity and an optional 12-hour or 24-hour clock. Adjust either in **Settings → Appearance**.
- If the browser stops, choose **Retry** to reopen the last available secure page or **New Tab** to start fresh. You can also retry missing images on an incomplete Paper page.

### Bug fixes

- Links and controls near page edges respond more reliably after zooming, changing resolution or entering Full Screen.
- Vertical scrolling works in more lists and panels. Supported readers now show loading feedback when a tap changes the page image without changing the address.
- Large images are processed in smaller sections to reduce memory stalls. A late response can arrive without forcing a restart.
- Paper and selectable-text PDFs preserve more visible headings and excerpts under clickable overlays.
- Fixed resolution choices change how much of the page fits on screen. Higher percentages show more content at a smaller size.
- Aligned **Copy Link** with the other long-press actions and improved detection of PDF import support on different firmware versions.

### Other changes

- Automatic image quality rises from 93% to 100% when you zoom in. Pallida remembers your display preferences.
- Horizontal swipes no longer send arrow keys. Use the site’s own controls or Type Folio arrows to turn pages.
- Private tabs and local files always use Compatibility. Private pages stay out of startup history and crash recovery.
- The launcher reuses Pallida’s vector artwork. The build verifies its upstream components, and the user guide covers the new controls.

## 0.7.1

- Start typing in the address bar to see matching bookmarks and history. The suggested ending is selected so you can keep typing. The keyboard starts in lowercase.
- Choose **Settings → Search** to change the search engine or turn off history matches, bookmark matches, address completion or web search individually.
- Use **Tab** and **Shift+Tab** on a web page, **Enter** to follow a link, **Space** or **Shift+Space** to scroll and **Alt+Left** or **Alt+Right** to go back or forward.
- Settings groups startup, search, privacy, passwords, appearance and downloads separately. **About Pallida** and **Help** are also in the sidebar.
- Open the menu with **Ctrl+M** and continue through Settings and dialogs with the Type Folio. Use the arrows to move the outline, **Enter** to choose and **Esc** to go back.
- **Tab** and **Shift+Tab** move between fields and buttons without submitting a form. Use **Shift+Enter** on a bookmark, history entry or tab for more actions.
- In Customize Toolbar, press **Enter** to add or remove a tool and **Shift+Left** or **Shift+Right** to move it.

## 0.7.0

- Press **Ctrl+M** on the Type Folio to open the menu. Move the highlight with the arrow keys and press **Enter** to choose an item.
- **Esc** dismisses Pallida dialogs even when a text field has focus. Reserved tablet shortcuts stay with reMarkable.
- Install or upgrade from one download, **Pallida-AppLoad.zip**. The ZIP includes license notices and a list of source files with download links and checksums.
- This release also includes the system font support, page loading indicators and Stop controls added since the last prerelease.

## 0.6.5

- Tapping a clickable cover or image card now gives the same feedback as following a title link.
- When a site fetches the next view inside the current page, the toolbar shows **Loading page…** and offers **Stop** while the data loads. This also works in Full Screen.

## 0.6.4

- The address bar darkens when you follow a link, including links that update the current page. It returns to normal when the new content appears.
- Full Screen shows a compact loading notice at the top. Tap × to stop a page load without leaving Full Screen.

## 0.6.3

- Use the tablet’s system fonts to display more languages, including Chinese, Japanese, Korean, Hindi and Thai. Coverage depends on the firmware.
- Removed the 12 standalone Liberation fonts from the ZIP. DejaVu remains available for extra characters and for devices without system fonts. The browser retains its emoji font and PDF resources.

## 0.6.2

- Added `Pallida-AppLoad.zip` with one complete folder for fresh installs. The separate Linux installer is now called `Pallida-Linux-installer.zip`.
- Added version history for the Changelog tab.

## 0.6.1

- Updated the About screen and corrected certificate warning text.
- Replaced embedded browser artwork and removed the animated desktop splash.
- Added a resource audit to the release downloads.

## 0.6.0

- Combined the app and browser runtime in one AppLoad folder. Profiles and settings stay outside the installation folder.
- Added a manual installation archive and matching upstream source downloads.
