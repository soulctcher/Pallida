// SPDX-License-Identifier: MPL-2.0

package main

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"hash/maphash"
	"net/url"
	"os"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"time"
)

func displayURL(raw string) (string, string) {
	u, err := url.Parse(raw)
	if err != nil || u.Hostname() == "" || len(u.Host) > 255 {
		return "Pallida", ""
	}
	// Leave authentication parameters and fragments out of the QML process.
	u.User = nil
	u.RawQuery = ""
	u.Fragment = ""
	u.ForceQuery = false
	site := u.Host
	if u.Scheme != "https" {
		site = "Insecure · " + site
	}
	if len(u.String()) > 2048 {
		u.Path = ""
		u.RawPath = ""
	}
	return site, u.String()
}
func (b *browser) frameQuality() int {
	if b.jpegQuality != 0 {
		return b.jpegQuality
	}
	if b.zoom > 100 {
		return 100
	}
	return 93
}

func (b *browser) capture() (update, error) {
	b.trimBeforeCapture()
	var msg update
	tabs, err := b.current()
	if err != nil {
		return msg, err
	}
	if err := b.describeTabs(tabs, &msg); err != nil {
		return msg, err
	}
	if b.measureSince == 0 || msg.Timing != nil && msg.Timing.Started < b.measureSince {
		msg.Timing = nil
	}
	var url string
	for _, t := range tabs {
		if t.Context == b.tab {
			url = t.URL
		}
	}
	if b.lastURL != url {
		b.lastURL = url
		b.star = ""
		if validURL(url) && b.native != nil {
			if r, err := b.native.call(b.ctx, command{Op: "star"}); err == nil {
				b.star = r.Guid
			}
		}
	}
	msg.Star = b.star
	// Use the existing isolated viewport query for timing. Adding another
	// browser round trip for every frame would distort the measurement.
	var reply struct{ Result struct{ Value string } }
	var flags struct {
		Editing, Reader, Waiting bool
		ReaderPage               int
		Drawn, Received          int64
		Width, Height            int
		Scene                    string
		Revision                 string
		LayoutMS                 int64
	}
	times := ""
	if t := msg.Timing; t != nil && time.Now().UnixMilli()-t.Loaded <= 6000 {
		times = "try { times = globalThis.pallidaTimings?.(" + strconv.FormatInt(t.Started, 10) +
			"," + strconv.FormatInt(t.Loaded, 10) + "," + strconv.FormatInt(t.Since, 10) + ") } catch {}"
	}
	layout := b.layoutProbe(&msg)
	expr := `(() => {
      let e = document.activeElement
      while (e?.shadowRoot?.activeElement) e = e.shadowRoot.activeElement
      const editing = !!e && !e.readOnly && (e.isContentEditable ||
        e.matches('textarea,input:not([type]),input:is([type=text],[type=number],[type=search],[type=url],[type=tel],[type=email],[type=password])'))
      const area = document.querySelector("app-manga-reader .reading-area")
      const picture = area?.querySelector("app-single-renderer .image-container > img#image-1")
      const reader = !!picture
      if (reader) area.toggleAttribute("data-pallida-site-scale", ` + strconv.FormatBool(b.siteScale) + `)
      let times
      ` + times + `
      const result={editing, reader, width:innerWidth, height:innerHeight, ...times}
      if (picture) {
        result.readerPage=globalThis.pallidaReaderPage?.(picture)
        result.waiting=!picture.complete
      }
      ` + layout + `
      return JSON.stringify(result)
    })()`
	err = b.call("script.evaluate", object{"expression": expr, "target": object{"context": b.tab, "sandbox": "pallida"}, "awaitPromise": false}, &reply)
	if err != nil {
		return msg, err
	}
	if json.Unmarshal([]byte(reply.Result.Value), &flags) == nil {
		msg.Editing, msg.Reader = flags.Editing, flags.Reader
		msg.ReaderPage = flags.ReaderPage
		// Replacing a picture in the current document does not start a
		// top-level navigation. Use the normal loading and Stop controls.
		if !flags.Waiting {
			b.readerStopped = false
		} else if !b.readerStopped {
			msg.Loading = true
			msg.Timing = nil
		}
	}
	// The browser can also restore a site's saved zoom during navigation.
	if err := b.syncRasterZoom(flags.Width, flags.Height); err != nil {
		return msg, err
	}
	quality := b.frameQuality()
	b.tiles.revision = flags.Revision
	if err = b.captureOutput(&msg, flags.Scene, flags.LayoutMS); err != nil {
		return update{}, err
	}
	// A redirect can finish while Gecko paints. Never attach a verified
	// indicator from the old document to a frame from another document.
	if msg.Security == "secure" {
		check, err := b.native.call(b.ctx, command{Op: "pageState"})
		if err != nil {
			return msg, err
		}
		s := check.State
		if s == nil || s.ID != b.tab || s.Document != msg.Document || s.URL != url || s.Security != msg.Security {
			return msg, browserError("library changed")
		}
		if s.Loading {
			msg.Loading = true
		}
		if !msg.Private && !msg.Loading && validURL(url) {
			msg.resume = url
		}
		if msg.Timing != nil && (s.Timing == nil || *s.Timing != *msg.Timing) {
			msg.Timing = nil
		}
	}
	if t := msg.Timing; t != nil {
		t.Capture = msg.captureMS
		if msg.Scene != nil {
			t.Renderer = b.renderer
		}
		t.JPEGQuality = quality
		t.RenderPercent, t.Zoom = b.renderPercent, b.zoom
		now := time.Now().UnixMilli()
		if flags.Received >= t.Started && flags.Received <= now {
			t.Loaded = flags.Received
		} else {
			t.LoadFallback = true
		}
		// A route may display a placeholder just before issuing the first
		// request. Its paint still belongs to this activation.
		earliest := t.Started
		if t.Route && t.Since > 0 {
			earliest = t.Since
		}
		if flags.Drawn >= earliest && flags.Drawn <= now {
			t.Drawn = flags.Drawn
		}
		t.Since = 0
	}
	msg.Status = "page"
	return msg, nil
}
func explain(e error) string {
	switch e.Error() {
	case string(errDelayed):
		return "The browser is slow to respond. Checking the page again…"
	case "library cycle":
		return "A folder cannot contain itself."
	case "library name":
		return "Enter a folder name."
	case "library tags":
		return "Use up to 32 tags with at most 80 characters each."
	case "library find":
		return "Could not finish searching this page. Try again."
	case "library location":
		return "Choose an available download folder."
	case "library save":
		return "Could not save. Check for a duplicate login or an empty password."
	case "library duplicate":
		return "This address is already bookmarked."
	case "library clear":
		return "Pallida could not clear all selected data."
	case "library expired":
		return "This selection expired. Try again."
	case "library missing":
		return "This bookmark is no longer available."
	case "library address":
		return "Enter an HTTPS address without a username or password."
	case "library changed":
		return "The page changed. Reopen the menu and try again."
	case "library unavailable":
		return "Could not complete this action. Reopen Pallida and try again."
	case "invalid address":
		return "Enter an HTTPS address without a username or password."
	case "no such history entry":
		return "No more pages in this direction."
	case "no other tab":
		return "Only one tab is open."
	case "pdf":
		return "Could not create this PDF. Try the visible area or a shorter page."
	case "scene":
		return "The text changed or is unavailable. Try again or choose Visible area (image only)."
	case "library pdfsize":
		return "This PDF exceeds the 64 MiB limit."
	case "library pdffile":
		return "The link did not return a complete PDF. Check whether you need to sign in."
	case "library pdftransfer":
		return "Could not download the PDF. Check the link and try again."
	case "library download":
		return "This download is unavailable. Refresh the list and try again."
	case "invalid viewport":
		return "This size is unavailable. Try a different zoom."
	}
	return "Could not complete that action. Try again or reload."
}
func (cmd command) navigates() bool {
	switch cmd.Op {
	case "go", "home", "reload", "back", "forward", "openBookmark", "openHistory", "openSuggestion", "viewDownload", "tracking":
		return true
	case "target":
		switch cmd.Value {
		case "new", "private", "open", "duplicate":
			return true
		}
	}
	return false
}

func runEngine(parent context.Context, home string) {
	ctx, cancel := context.WithCancel(parent)
	defer cancel()
	enc := json.NewEncoder(os.Stdout)
	send := func(u update) {
		if enc.Encode(engineReply{update: u, Resume: u.resume}) != nil {
			cancel()
		}
	}
	fatal := func(s string) {
		if ctx.Err() == nil {
			send(update{Fatal: true, Error: s})
		}
	}
	if !validHome(home) {
		fatal("Check the HTTPS home address.")
		return
	}
	requests := make(chan command, 64)
	interrupt := make(chan struct{}, 1)
	go func() {
		defer cancel()
		scan := bufio.NewScanner(os.Stdin)
		for scan.Scan() {
			var cmd command
			if json.Unmarshal(scan.Bytes(), &cmd) != nil {
				continue
			}
			if cmd.Op == "stop" {
				select {
				case interrupt <- struct{}{}:
				default:
				}
				continue
			}
			select {
			case requests <- cmd:
			case <-ctx.Done():
				return
			}
		}
	}()
	var first command
	for first.Op != "start" {
		select {
		case <-ctx.Done():
			return
		case first = <-requests:
		}
	}
	send(update{Status: "launch"})
	profile := "/profile/browser"
	if runtime.GOARCH != "arm64" {
		path, err := os.MkdirTemp("", "pallida-session-")
		if err != nil {
			fatal("Could not create a temporary profile.")
			return
		}
		defer os.RemoveAll(path)
		profile = filepath.Join(path, "browser")
	}
	b, closeBrowser, err := startBrowser(ctx, profile)
	defer closeBrowser()
	if err != nil {
		fatal("Pallida did not start. Try again.")
		return
	}
	if err = b.init(); err != nil {
		fatal("Could not connect to the browser. Check the installation.")
		return
	}
	b.interrupt = interrupt
	b.tiles.send = func(layer layerPacket) error {
		if err := enc.Encode(engineReply{Layer: &layer}); err != nil {
			cancel()
			return err
		}
		return nil
	}
	b.jpegQuality = first.JPEGQuality
	b.renderer = rendererMode(first.Developer, first.Renderer)
	if first.Developer {
		b.measureSince = time.Now().UnixMilli()
	}
	b.onLink = func(opening bool) {
		if opening {
			send(update{Status: "opening"})
		} else {
			send(update{Status: "linkUpdated"})
		}
	}
	send(update{Status: "loading", Loading: true})
	target := home
	if validHome(first.Value) {
		target = first.Value
	}
	first.Value = ""
	if err = b.apply(first, target); err != nil {
		fatal("Could not open the page. Check your connection.")
		return
	}
	var events <-chan update
	var progress <-chan struct{}
	if b.native != nil {
		events = b.native.events
		progress = b.native.progress
	}
	var tick <-chan time.Time
	var last time.Time
	schedule := func(wait time.Duration) {
		if tick == nil {
			wait = max(wait, 350*time.Millisecond-time.Since(last))
			tick = time.After(wait)
		}
	}
	// Draw as soon as the page has a document. Keep a deadline for pages
	// which render progressively while waiting for scripts.
	firstDocument := b.firstDocument
	schedule(1100 * time.Millisecond)
	// Allow lazy images and canvas readers a final repaint after an action.
	settle := time.NewTimer(5 * time.Second)
	var latePaint, loadCheck, retryImages <-chan time.Time
	var retries imageRetries
	defer settle.Stop()
	// Retain only fingerprints and drawing metadata between frames.
	seed := maphash.MakeSeed()
	var previous uint64
	var previousPicture int
	var lastCapture int64
	failures := 0
	handle := func(err error, navigation bool) bool {
		var problem browserError
		if !errors.As(err, &problem) {
			fatal("The browser stopped responding.")
			return false
		}
		out := update{Error: explain(err)}
		if errors.Is(err, errDelayed) {
			schedule(0)
		}
		if navigation {
			out.Status = "navigationError"
			schedule(0)
		}
		send(out)
		return true
	}
	for {
		select {
		case <-ctx.Done():
			return
		case <-interrupt:
			if err := b.stop(); err != nil && !handle(err, false) {
				return
			}
			schedule(30 * time.Millisecond)
		case <-loadCheck:
			loadCheck = nil
			schedule(0)
		case signal := <-b.links:
			b.linkFeedback(signal)
		case <-progress:
			// Re-read the selected tab after redirects and tab switches. A
			// queued event may already refer to a previous navigation.
			r, err := b.native.call(ctx, command{Op: "pageState"})
			if err == nil && r.State != nil && r.State.ID == b.tab && r.State.Loading {
				send(update{Status: "progress", Loading: true})
			}
			schedule(110 * time.Millisecond)
		case event, ok := <-events:
			if !ok {
				events = nil
				send(update{Status: "dismiss"})
				continue
			}
			send(event)
		case cmd := <-requests:
			if cmd.Op == "start" {
				continue
			}
			if cmd.navigates() {
				b.tiles.last = nil
				send(update{Status: "loading", Loading: true})
				previous = 0
			}
			switch cmd.Op {
			case "panBounds":
				// A preview probe must never move the page or schedule a frame.
				bounds, err := b.pan(cmd.X, cmd.Y, 0)
				if err == nil {
					send(update{Status: "panBounds", Revision: cmd.Serial, Pan: bounds})
				}
				continue
			case "displayOptions":
				if !cmd.Developer {
					b.measureSince = 0
				} else if b.measureSince == 0 {
					b.measureSince = time.Now().UnixMilli()
				}
				renderer := rendererMode(cmd.Developer, cmd.Renderer)
				if b.jpegQuality != cmd.JPEGQuality || b.renderer != renderer {
					b.tiles.last = nil
					b.sceneDocument = ""
					retryImages = nil
					retries = imageRetries{}
					b.jpegQuality = cmd.JPEGQuality
					b.renderer = renderer
					previous = 0
					// Recapture the current page without requesting it again.
					schedule(0)
				}
				continue
			case "suggest":
				// A failed lookup must never interrupt typing or navigation.
				r, _ := b.native.call(ctx, cmd)
				send(update{Status: "suggest", Revision: cmd.Delta, Panel: r.Panel})
				continue
			case "bar":
				u, err := b.library(command{Op: "bookmarks"})
				if err == nil {
					u.Status = "bar"
					send(u)
				}
				continue
			case "setHome":
				if validHome(cmd.Value) {
					home = cmd.Value
				}
				continue
			case "find", "endFind", "zoom", "identity", "resetPermissions", "tracking", "context", "target":
				u, err := b.pageTool(cmd)
				if err != nil {
					if !handle(err, cmd.navigates()) {
						return
					}
					continue
				}
				send(u)
				if u.Status != "loading" && cmd.Op != "zoom" && cmd.Op != "find" && cmd.Op != "endFind" {
					continue
				}
				if u.Status == "loading" {
					previous = 0
				}
			case "fetchPDF", "pollPDF", "cancelPDF", "importLinkedPDF":
				u, err := b.pdfLinkAction(cmd.Op)
				if err != nil {
					if !handle(err, false) {
						return
					}
				} else if u.Status != "" {
					send(u)
				}
				continue
			case "moveDownload", "history", "openHistory", "openSuggestion", "removeHistory", "downloads", "pauseDownload", "resumeDownload", "cancelDownload", "forgetDownload", "deleteDownload", "clearDownloads", "startDownload", "viewDownload", "importDownload", "print":
				u, err := b.tools(cmd)
				if err != nil {
					if !handle(err, cmd.navigates()) {
						return
					}
					continue
				}
				send(u)
				if u.Status != "loading" {
					continue
				}
			case "addBookmark", "addFolder", "editFolder", "removeFolder", "moveBookmark", "saveDestination",
				"info", "bookmark", "bookmarks", "openBookmark", "removeBookmark", "getBookmark", "editBookmark",
				"acceptLogin", "declineLogin", "passwords", "askOn", "askOff", "addLogin", "editLogin", "removeLogin",
				"settings", "cookiePolicy", "saving", "autofill", "clearData":
				u, err := b.library(cmd)
				if err != nil {
					if !handle(err, cmd.navigates()) {
						return
					}
					continue
				}
				send(u)
				if cmd.Op != "openBookmark" {
					continue
				}
			default:
				if err := b.apply(cmd, home); err != nil {
					if !handle(err, cmd.navigates()) {
						return
					}
					continue
				}
			}
			if cmd.Op == "newTab" || cmd.Op == "privateTab" || cmd.Op == "normalTab" || cmd.Op == "switchTab" || cmd.Op == "closeTab" || cmd.Op == "nextTab" {
				send(update{Status: "loading"})
				previous = 0
			}
			schedule(110 * time.Millisecond)
			retryImages = nil
			retries = imageRetries{}
			settle.Reset(2200 * time.Millisecond)
			if cmd.Op == "tap" {
				latePaint = time.After(5600 * time.Millisecond)
			}
			if cmd.Op == "paint" || cmd.Op == "size" {
				b.tiles.force = true
				previous = 0
			}
		case <-retryImages:
			retryImages = nil
			schedule(0)
		case <-firstDocument:
			firstDocument = nil
			tick = time.After(65 * time.Millisecond)
		case <-b.changed:
			schedule(170 * time.Millisecond)
		case <-settle.C:
			schedule(0)
		case <-latePaint:
			latePaint = nil
			schedule(0)
		case <-tick:
			tick = nil
			u, err := b.capture()
			last = time.Now()
			if err != nil {
				failures++
				if failures < 4 {
					schedule(500 * time.Millisecond)
					continue
				}
				if !handle(err, false) {
					return
				}
				failures = 0
				continue
			}
			failures = 0
			b.tiles.force = false
			if !u.Scene.hasGaps() {
				retries = imageRetries{}
				retryImages = nil
			} else if retryImages == nil {
				retryImages = retries.schedule(u.Scene)
			}
			if u.Address != "" {
				firstDocument = nil
			}
			fingerprint := u.fingerprint(seed)
			// Even pixel-identical pages need a frame acknowledging the turn.
			if previous != 0 && fingerprint == previous && previousPicture == u.ReaderPage {
				u.Frame = ""
				u.Scene = nil
				u.Sample = nil
				if u.Timing != nil {
					u.Timing.Capture = lastCapture
				}
			} else {
				previous = fingerprint
				previousPicture = u.ReaderPage
				lastCapture = u.captureMS
				b.tiles.last = nil
				if u.Scene != nil && u.Scene.View != "" {
					b.tiles.last = u.Scene
				}
			}
			send(u)
			// Cover missed completion notifications during browser-window changes.
			loadCheck = nil
			if u.Loading {
				loadCheck = time.After(1250 * time.Millisecond)
			}
		}
	}
}

func parseAddress(s string) string {
	s = strings.TrimSpace(s)
	if !strings.Contains(s, "://") {
		s = "https://" + s
	}
	return s
}
