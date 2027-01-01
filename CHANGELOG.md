# Pallida changes

## 0.7.2

- Pallida checks the tablet’s QMLDiff table for PDF import support. If saving to My files is unavailable, you can still use Downloads.
- On image-heavy pages, Pallida now asks the browser to release unused memory before capturing another frame. A delayed response can arrive without forcing a browser restart.
- If the browser stops, choose **Retry** to reopen the last available secure page or **New Tab** to start fresh. Private pages stay out of recovery. Pallida also frees unused page images sooner.
- Pinch or spread two fingers to zoom. Horizontal swipes pan wide pages and scrollable sections. They no longer send arrow keys.
- In developer mode, the status bar shows the frame dimensions beside Render. Tap the percentages to change JPEG quality, viewport size or page zoom. A larger fixed viewport fits more of the page on screen.
- Total now includes late page data and early painting, counting the overlap once. Existing page timing entries also show the corrected totals.
- Links and controls near the bottom of the page now respond to taps, including in Full Screen and after changing zoom.
- Zooming in keeps the full frame resolution and automatically raises JPEG quality from 93% to 100%. In **Developer Options**, choose a fixed quality and compare it in **Page timings**.
- Hold a PDF link and choose **Save PDF to My files…**. Confirm the folder to save the original document without opening the viewer or keeping a copy in Downloads.
- Open the menu with **Ctrl+M** on the Type Folio or tap the menu button. Turn on **Settings → Appearance → Status Bar** to see page activity. Full Screen keeps the entire display for the page.
- Tap the fox in **About Pallida** ten times to toggle **Developer Options**. Enable Load, Render and Total individually or review local page timings and session events. All three timers start off.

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
