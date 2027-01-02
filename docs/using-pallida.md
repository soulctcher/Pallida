# Using Pallida

[Install or upgrade](install.md) · [Pallida overview](../README.md)

## First steps

Open **Pallida** in AppLoad. A fresh installation opens a local New Tab. Wait until the address bar says **New Tab** or shows your saved home page. Use your finger or the Marker. Move the Marker away from the screen before switching to fingers.

Tap a text field to type. Pallida leaves room for the reMarkable keyboard when it appears. If the tablet keyboard is absent, Pallida shows its own keys. **Shift** changes one letter, **#+=** opens symbols and **Tab** moves between fields. The toolbar keyboard icon toggles the keys manually.

- The toolbar has Back, Forward, Reload, Home, the address field, a bookmark star, the keyboard, the three-line application menu and Close. Tap the address or press **Ctrl+L** to enter an HTTPS URL or a search. The displayed address omits queries and fragments.
- On the **Type Folio**, press **Ctrl+M** while viewing a page to open or close the menu. Use **Up** and **Down** to move between rows and **Left** and **Right** to move along a row. **Enter** chooses the highlighted item. **Right** also opens Image quality, Render resolution, More Tools or Help. **Left** returns to the main menu.
- In Settings and dialogs, follow the dark outline. **Tab** moves to the next field or button and **Shift+Tab** moves back. In text fields, **Left** and **Right** move the cursor. **Up** and **Down** leave the field. On a bookmark, folder, history entry or tab, **Shift+Enter** opens the same actions as a long press.
- **Esc** dismisses the current Pallida dialog or returns to its parent. In the address bar, it dismisses suggestions first. Press it again to cancel editing. In Full Screen, it restores the toolbar once loading finishes.
- When you follow a link or tap a clickable cover, the address bar darkens. **Opening link…** confirms the tap. Some sites load the next view inside the current page, so you may see **Loading page…** and **Stop** before the address changes.
- In supported single-page readers, tapping the left or right side gives the same feedback as opening a link, including in Full Screen. The site controls which way the page turns.
- During a page load, **Loading page…** appears with a steady hourglass. Tap × in the Reload position to **Stop**, or inside the address bar if you removed Reload. In Full Screen, tap × on the notice at the top. Stop keeps the part already displayed when possible. Press **Esc** to stop or **Ctrl+R** to reload.
- On a web page, use **Tab** and **Shift+Tab** to move through links and controls. **Enter** follows a focused link. **Space** scrolls down and **Shift+Space** scrolls up when the page is not using them for a control. Arrow keys also reach the page in Full Screen. **Alt+Left** goes back and **Alt+Right** goes forward.
- Swipe vertically to scroll. Swipe left to reveal the right side of a wide page, or right to move back. Start a swipe inside a wide table or scrollable section to pan it. A horizontal swipe has no effect when the content fits. Use a site's own page controls or the Type Folio arrows to turn pages.
- Spread two fingers to zoom in or pinch them together to zoom out. The preview shows the zoom level. Lift a finger to apply it. Pallida tries to keep the point between your fingers in view as the site adjusts its layout. Move the Marker away from the screen before using two fingers.
- **Menu → Find in Page** or **Ctrl+F** opens a search bar. Type a phrase. The arrows step through matches, including those off screen. Use **Tab** to reach the match controls. Choose **Highlight All**, **Match Case**, **Whole Words** or **Match Accents**. Press **Enter** for the next match or **Esc** to finish.
- **Menu → Zoom** changes the site’s page size from 30% to 300%. Tap **−** or **+**, or tap the percentage to reset to 100%. Keyboard shortcuts are **Ctrl+−**, **Ctrl++** and **Ctrl+0**. **More Tools** includes Redraw, Close tab and Send Escape.
- Tap the **Full Screen** icon beside Zoom to hide the toolbar. By default, this uses the full display resolution (1620 × 2160 on a Paper Pro in portrait). Hold still on a page for about a second and lift to restore the toolbar.
- In supported single-page readers, **Menu → Fit page** starts on. Pallida centers the complete page at its original proportions, with margins when needed. Tap **Fit page** to switch back to the site's sizing for this session. Swipe up to see the bottom of a tall page in that mode. This setting stays local to Pallida. It leaves continuous scrolling, two-page spreads and other devices alone.
- [**Menu → Help → About Pallida**](images/about.png) shows the Pallida version, device, architecture, credits and links to the repository, releases and license. **Help → Pallida user guide** opens this guide on GitHub.
- **Menu → Quit** or the toolbar **×** closes the browser. Allow a few seconds for profile shutdown before reopening. Log out of the site before lending the tablet to someone else.

If the browser stops while Pallida is open, choose **Retry** or press **Enter** to reopen the last available secure page. Pallida keeps its address in memory for this session. Check your place before tapping again. The site controls how much progress it saves. Retry doesn’t repeat taps, submit forms or restore other tabs.

Choose **New Tab** or press **Ctrl+T** to start fresh if the page keeps failing. Private pages and local files can’t be restored. If Pallida can’t recover an address, it offers a new tab instead.

Pallida shows one tab at a time. The browser handles cookies, JavaScript, images and HTTPS. Pallida forwards input and shows compressed snapshots, so page changes can lag. Desktop file pickers, add-ons and permission dialogs are unavailable. Page alerts and confirmations are dismissed. WebGL, audio, camera and microphone access are disabled. Some sites require features this frontend does not provide.

## Site information and long presses

Tap the shield at the left of the address bar to open [Site Information](images/site-information.png). A checked shield means the browser verified the connection. Check the host name before entering a password. A warning means the connection could not be verified. Local pages have no shield.

- Tap **Connection secure** to see the certificate, issuer, validity dates, fingerprint and encryption details.
- **Enhanced Tracking Protection** changes protection for this site and reloads the page after confirmation. Save any edits first.
- **Permissions** lists site-specific decisions and lets you reset them. **Clear cookies and site data** asks you to confirm the domain before clearing it and its subdomains. You may be signed out.

Hold still with a finger or the Marker for about 0.6 seconds. The context menu opens while you’re still pressing. Lift, then tap an option. Hold a link to copy it, bookmark it, save it or open it in a new tab or private window. Hold an image to open, save or copy its link. Hold selected text to copy or search it. Hold the page or the address bar for page actions. Holding a tab, bookmark, folder or history entry brings up actions for that item. Full Screen reserves this gesture for restoring the toolbar.

## Address bar

Press **Ctrl+L** or tap the address bar. Start typing a page title or address to see [local suggestions](images/address-bar.png). Pallida checks the tablet’s bookmarks and browsing history. A star marks a bookmark and a clock marks a visit. Private tabs skip history.

- If Pallida selects a suggested ending, keep typing to replace it or press **Backspace** to remove it. Press **Enter** to visit the address shown.
- Press **Down** or **Tab** to highlight a result. **Up** or **Shift+Tab** moves back. Press **Enter** or tap a result to open the saved link, including its original query and fragment.
- To search for the exact words you typed, choose **Search with** followed by your search engine. No search terms leave the tablet until you submit a search.

## Settings and search

Choose **Menu → Settings** or type `about:preferences` in the address bar. **Find in Settings** searches the tablet controls. The page runs locally in AppLoad. Close it to return to the same tab.

On the Type Folio, choose a category with **Up** or **Down**, then press **Right** or **Enter** to open its options. **Left** returns from an option to the category list. From the first option, press **Up** to search. Type a few letters, then press **Down** to reach the first result.

[**Settings → Search**](images/search.png) includes **Default search engine**. Choose Google (default), Bing, DuckDuckGo, Brave, Startpage or Wikipedia. A submitted search goes to the selected provider, including in private windows. Under **Address bar**, choose whether to show **Browsing history** and **Bookmarks**, **Complete addresses** or **Search the web**. Turn off address completion to keep the list without filling the field. Turn off web search to accept only addresses and local settings routes in the bar.

**Settings → About Pallida** shows the installed version, credits and project links. **Help** opens this guide.

## Home and toolbars

**Menu → Settings → Home and startup → Home** changes the startup page and the Home button together. Enter a plain HTTPS address, tap **Use Current Page** to use the current address without its query or fragment, or **Restore Default** to open a local New Tab. Tap **Save**. Back returns to the previous settings screen. With the keyboard visible, Back hides it first.

Open **Settings → Appearance → Customize Toolbar** or **More Tools → Customize Toolbar**. Drag a button from Available tools to the top strip, then drop it at the insertion line. Drag a button along the strip to move it, or down into Available tools to remove it. Add dividers and flexible spaces the same way. Keep the address field and up to ten other items. The application menu, Close and private indicator have reserved positions. **Restore Defaults** resets the preview. **Done** saves it and **Cancel** keeps the previous layout.

With the Type Folio, use the arrows to highlight a tool. Press **Enter** to add it from Available tools or remove it from the strip. **Shift+Left** and **Shift+Right** move the highlighted tool along the strip. Choose **Done** to save.

Turn on **Settings → Appearance → Bookmarks Toolbar** or press **Ctrl+Shift+B** to show quick links below the address field. The first four bookmarks or folders in the library are visible. The book icon opens the full list.

## Image quality and render resolution

Open the main menu and look just below **Zoom**. Both settings start on **Automatic**. The menu shows the percentage in use. Your choices apply immediately and stay in effect when you reopen Pallida.

- **Image quality** controls JPEG compression. **Automatic** uses 93% at normal zoom or below and 100% when you zoom in. Choose 50%, 75%, 93% or 100% for a fixed quality, or choose **Custom quality…** and enter a whole number from 1 to 100. Pallida keeps your last custom value alongside the presets, including in **Page display**. Lower values produce smaller images. This setting leaves native text and the viewport size unchanged.
- **Render resolution** sets how much of the page fits on screen. Choose 33%, 50%, 75% or 100% of the available width and height. Each choice lists its pixel dimensions. At 100%, the site gets twice the width and height it gets at 50%. You see more content, text gets smaller and some sites switch to a wider layout. Use **Zoom** to enlarge text.
- **Automatic** resolution keeps the layout at a comfortable size and draws at 50% with the toolbar visible or 100% in Full Screen. A fixed choice changes the layout in both views.

## Status bar and developer options

Turn on **Settings → Appearance → Status Bar** to see page activity at the bottom of the screen. The bar starts off and hides while typing or using Full Screen. By default it shows only page activity.

Tap the fox ten times in **About Pallida** to enable developer mode. Open **Settings → Developer Options** at the bottom of the sidebar and choose which timers and percentages to show. All six switches start off. The switches affect the status bar only. Developer mode records measurements even with the bar hidden.

- **Load** runs from the first request to the last observed response for the page or new view. A tilde (~) means the browser's load signal supplied the end time. Background traffic, streaming data and content loaded later may fall outside this measurement.
- **Render** runs from the first paint the browser reports to the last changed frame Pallida submits for display. It includes text, layout, images and the frontend. For a new view within a page, Pallida estimates the start from the first animation frame after the link changes the content. A dash means the start was unavailable.
- **Total** covers both intervals, counting overlap once. It starts when the first request or first paint occurs, whichever comes first. It ends when both the last page data and the final frame have arrived. If the last visible change occurs at 10 seconds and the last data arrives at 12 seconds, Total is 12 seconds.

Pallida usually spaces captures at least 350 ms apart, measured from the end of one capture to the start of the next. The browser continues working during that gap. A capture with no visual change does not move the end time. After loading, Pallida waits for 900 ms without a changed frame, up to three seconds or until you interact. This waiting time is excluded. Qt reports when it queues the frame for display. The tablet does not report when the ink finishes refreshing. An asterisk (*) means only the time until the image was ready was available.

Turn on **Image quality**, **Render resolution** or **Page zoom** independently to see **JPG**, **Render** or **Zoom** in the status bar. Render also shows the actual image dimensions in pixels. Tap any displayed percentage to open **Page display** and adjust all three values without reloading the page.

Open either log from **Developer Options**.

- **Page timings** (`about:timings`) keeps the 40 most recent completed measurements on this device, newest first. **JPEG**, **Size** and **Zoom** show the settings used for each page. **Capture** measures how long the browser spent preparing the frame, including any layout extraction and image captures. To compare settings, change one at a time and reload the same page several times.
- **Session log** (`about:events`) shows the last 60 browser events with elapsed times since launch. It clears when you quit.

The logs omit URLs, page titles, form data and private browsing. Use **Clear log** on either page to erase its entries. Tap the fox ten more times to turn off developer mode, clear both logs and hide the timers and percentages. Your image quality and resolution choices stay in effect.

### Compare rendering engines

Open **Settings → Developer Options → Rendering engine**. Changing the engine redraws the current page without reloading it. Choose **Standard** to return to the default at any time. Turning off developer mode also restores Standard.

- **Standard** displays an image of the browser viewport.
- **Native QML** stays selected until you change it or turn off developer mode. It draws text, backgrounds and images separately, using the browser’s layout and input handling. Photos, illustrations and some controls still use JPEG images. Text spacing may change and complex pages can take longer to draw.
- **Compare** prepares both versions when available. Tap **Standard**, **Native**, **Overlay**, **Changes** or **Bounds** at the bottom of the page, or press **Ctrl+1** through **Ctrl+5** in that order. Overlay superimposes the two versions. Changes darkens areas that differ. Bounds outlines each piece of the native layout. Leave Full Screen to see the controls. Compare shows Standard alone on private pages and unsupported layouts.

**Native QML never switches to Standard automatically.** It can simplify shadows, gradients and other visual effects while keeping text and images. The status bar still shows **Native QML** in that case. If content is missing, the status bar shows **Partial QML**.

- Pallida handles large images in pieces. When memory runs low, it marks missing pieces and tries again automatically. If the page is unchanged, Pallida can keep the pieces already shown and fill in the gaps. Tap **Retry** to try again without reloading. Small markers show an ×.
- **Image failed to load** means the browser could not load the image from the site. Use **Reload** to request the page again.
- Private pages, protected forms and layouts with no usable content show an explanation. **Retry** tries Native QML again. **Use Standard** changes your saved engine choice and redraws the same page.

**Latest frame** in the engine menu shows capture time, approximate frame size and browser memory when available. For a partial page it also shows how many text fragments and image regions were drawn and why any regions were skipped. Test each engine separately for speed. Compare does both jobs. In Native QML the resolution readout shows the browser layout dimensions in CSS pixels.

**Menu → Save as PDF → Visible area with text** keeps text searchable even when styling is simplified. The option is hidden for **Partial QML** pages. Images, complex controls and clipped portions can stay as pictures. If the page changes during export, wait for it to settle and try again.

## Tabs, private browsing and history

- **New Tab** or **Ctrl+T** opens an address field. Tap a tab to switch to it, or tap the **Tabs** icon next to **New Tab** in the menu. The tab strip appears with the second tab. The plus button opens another tab. **Ctrl+W** closes the active tab or quits from the last tab.
- **New Private Window** or **Ctrl+Shift+P** opens a private window. Its tabs share a private session. Look for the purple mask on the toolbar. Tap it for privacy information or to open a regular tab. The mask and tab strip are hidden in Full Screen along with the other controls.
- Closing the last private tab discards that session's cookies and site storage. Private pages stay out of browsing history. Bookmarks, downloads, saved PDFs and settings changes persist. Private browsing does not hide network activity.
- **History** or **Ctrl+H** lists visited web pages, newest first. Tap a page to reopen it. The row's × removes visits to that address after confirmation. **Clear browsing history** removes all visits after confirmation.

## Save a linked PDF

Hold an HTTPS link with your finger or Marker and choose **Save PDF to My files…**. Check the filename and site, tap **Save to** if you want a different folder, then tap **Save**. The folder choice applies only to this file. You can cancel during the download.

Pallida saves the original document without opening the viewer or leaving a copy in Downloads. The limit is 64 MiB. Documents saved in My files can sync with your account, even when saved from a private tab.

The shortcut appears when the link address or suggested filename ends in `.pdf` or the site labels the link as a PDF. Otherwise, try **Save Link As…**, open **Downloads**, select the completed PDF and choose **Save to My files**. This route keeps the download.

## Save as PDF

Choose **Menu → Save as PDF** or press **Ctrl+P**. Check the folder under **Save to**, then choose a format.

- **Visible area with text** appears first when [Native QML or Compare](#compare-rendering-engines) has a complete layout with text in a regular tab. You can search and highlight the text Pallida draws separately. Words in images and the cut-off end of a line beside an ellipsis can stay part of the picture. The menu tells you if Pallida simplified the styling.
- **Visible area (image only)** saves a snapshot at the current scroll position on one sheet, excluding the toolbar. You can draw on the PDF, but there’s no text for the highlighter to snap to. Full Screen gives a higher resolution image.
- **Whole page** uses the site’s print layout and splits the document into pages. Try this if you need text and the first option is unavailable. Sites may change or hide content when printing. Content that hasn’t loaded yet may be absent.

Choose **Settings → Downloads → Save as PDF** or tap **Save to** in the print dialog to pick a destination. On the first save to the default location, Pallida asks the tablet to create **Pallida PDFs** at the top level of My files. You can also select My files itself or an existing folder. If the destination is removed, choose another one. PDFs appear as reMarkable documents and can sync with your account. This also applies to PDFs saved during private browsing. Wait for confirmation before quitting. The transfer limit is 64 MiB.

Pallida uses the tablet’s document service to add PDFs to My files. If **Save as PDF** says this is unavailable, check that XOVI’s QMLDiff table matches your firmware and reopen Pallida. You can still hold a PDF link and choose **Save Link As…** to keep it in Downloads. If only folder creation fails, choose an existing folder or the top level of My files.

## Downloads

Open **Settings → Downloads → Save files to**. Choose **Downloads**, **Documents**, **Books**, **Images** or a custom folder name. All these locations are inside Pallida’s private downloads directory. The PDF destination in My files is separate.

Turn on **Always ask where to save files** for a folder choice as each transfer finishes. The file stays in the default folder if you dismiss the choice. To move it later, tap the completed transfer in **Downloads** and choose **Save files to**.

Follow a download link or use **Menu → Downloads → New download** with an HTTPS file address. Open **Downloads** or press **Ctrl+J** to see progress. Tap a transfer to pause, resume, retry or cancel it. A transfer may restart from the beginning if the server cannot resume it.

Open supported images, text files and PDFs in a tab. For a downloaded PDF, **Save to My files** copies it into your selected folder. Other formats remain in the browser's downloads directory. Pallida never executes downloaded programs. **Remove from list** and **Clear list** keep completed files. **Delete file** removes a file after confirmation. Previously imported copies in My files are separate. Private downloads have a separate list and leave the downloaded files on the tablet.

## Bookmarks

Tap the **star** or press **Ctrl+D** to save the current page. Tap the filled star to edit it. Bookmarks keep the entire URL, including query parameters and fragments. Avoid saving temporary sign-in links.

Open [**Menu → Bookmarks**](images/bookmarks.png) or press **Ctrl+Shift+O** or **Ctrl+B**. Tap an entry to visit the page or open a folder. Icons come from the browser’s local cache. Sites without a saved icon show an initial.

- **Add Bookmark** saves an HTTPS address. **New Folder** creates a folder inside the current one. The top level is the Pallida folder in Other Bookmarks.
- **Edit** changes the name, URL, comma-separated tags or **Location**. Change a bookmark’s or folder’s location to move it. **Remove** asks for confirmation. Removing a folder also removes everything inside it.
- **Search** looks through names, addresses and tags in all folders. **Sort** offers Manual order, Name and Most recently added. In manual order, hold an entry and choose **Move Up** or **Move Down**.

## Passwords

On a supported HTTPS form, check the site in the **Save password?** or **Update password?** prompt, then choose **Save**, **Update** or **Not now**. Prompts time out after one minute. An existing session can keep you signed in without creating a saved password. Sites with custom sign-in flows may never trigger a prompt.

- **Menu → Passwords** lists saved website logins, with the current site first. Choose **Add password** to enter a website, username and password manually. Only the site's origin is stored for a login.
- Tap a login to edit its username or enter a **New password**. Leave the new password blank to keep the existing one. **Remove** asks for confirmation. Change the password on the website separately.
- **Ask to save on this site** controls offers for the current site. **Settings → Passwords and autofill** controls saving and autofill globally. Turning off password saving also suspends autofill. Revisit a page to test changed preferences.

**Anyone who can open Pallida can use saved logins and active sessions.** Use a device passcode and only save passwords on a trusted tablet. The browser manages the local password store. Pallida does not offer a Primary Password screen, password reveal, export, account sync or a dropdown to select among several logins on a site. A previously saved password is never sent to the editor.

## Privacy and security

Open **Menu → Settings → Privacy and security**. **Cookies and site data** offers Standard protection, blocking third-party cookies or blocking all cookies. Stricter settings can prevent sign-in. **Clear browsing data** lets you clear the current site and its subdomains, all cookies and site data, cached files and pages, or browsing history. Each choice asks for confirmation. Clearing cookies can sign you out. Saved passwords and bookmarks remain. Clearing history leaves open pages in place.

To speed up repeat visits, Pallida can reuse up to 48 MiB of cacheable website files on disk for regular browsing. Choose **Clear browsing data → Cached files and pages** to remove them. The next visit may take longer. The browser process starts when you open Pallida and exits on Quit.
