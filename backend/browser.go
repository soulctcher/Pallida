// SPDX-License-Identifier: MPL-2.0

package main

import (
	"context"
	_ "embed"
	"encoding/json"
	"errors"
	"net"
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"syscall"
	"time"

	"github.com/gorilla/websocket"
)

//go:embed user.js
var prefs []byte

//go:embed userContent.css
var css []byte

//go:embed observe.js
var observer string

type object = map[string]any
type response struct {
	ID     int             `json:"id"`
	Method string          `json:"method"`
	Result json.RawMessage `json:"result"`
	Error  string          `json:"error"`
	Params struct {
		Channel string
		Source  struct{ Context string }
		Data    struct{ Value bool }
	} `json:"params"`
}
type linkSignal struct {
	context string
	opening bool
}
type browser struct {
	memory                          memoryGuard
	expired                         int
	ctx                             context.Context
	ws                              *websocket.Conn
	changed                         chan struct{}
	links                           chan linkSignal
	onLink                          func(bool)
	interrupt                       <-chan struct{}
	zoom                            int
	cssWidth, cssHeight             int
	rasterScale                     float64
	jpegQuality                     int
	renderer                        string
	sceneDocument                   string
	tiles                           imageStream
	renderPercent                   int
	firstDocument                   chan struct{}
	responses                       chan response
	id                              int
	tab                             string
	width, height                   int
	scale                           float64
	siteScale                       bool
	readerStopped                   bool
	native                          *integration
	measureSince                    int64
	version, buildID, star, lastURL string
	known                           map[string]bool
	target                          *contextTarget
	linkedPDF                       *linkedPDF
	downloads                       string
}

func startBrowser(ctx context.Context, profile string) (*browser, func(), error) {
	noop := func() {}
	if err := os.MkdirAll(filepath.Join(profile, "chrome"), 0700); err != nil {
		return nil, noop, err
	}
	downloads := filepath.Join(profile, "downloads")
	if err := os.MkdirAll(downloads, 0700); err != nil {
		return nil, noop, err
	}
	for file, data := range map[string][]byte{"user.js": prefs, "chrome/userContent.css": css} {
		if err := os.WriteFile(filepath.Join(profile, file), data, 0600); err != nil {
			return nil, noop, err
		}
	}
	serverPath := filepath.Join(profile, "WebDriverBiDiServer.json")
	os.Remove(serverPath)
	exe := os.Getenv("PALLIDA_FIREFOX")
	if runtime.GOARCH == "arm64" {
		exe = "/pallida/pallida"
	}
	bundled := exe != ""
	args := []string{"--no-remote", "--headless", "--profile", profile, "--remote-debugging-port", "0", "about:blank"}
	if bundled {
		// Gecko reads the custom application definition only when -app is first.
		ini := filepath.Join(filepath.Dir(exe), "browser", "application.ini")
		args = append([]string{"-app", ini}, args...)
	} else {
		exe = "firefox"
	}
	cmd := exec.Command(exe, args...)
	cmd.Env = append(os.Environ(), "MOZ_HEADLESS=1", "MOZ_CRASHREPORTER_DISABLE=1", "MOZ_ENABLE_WAYLAND=0", "GSETTINGS_BACKEND=memory", "PULSE_SERVER=unix:/nonexistent", "NO_AT_BRIDGE=1")
	// Allow the longest Paper Pro dimension plus browser chrome on either
	// axis. A smaller screen can paint the page but clips trusted taps.
	cmd.Env = append(cmd.Env, "MOZ_HEADLESS_WIDTH=2304", "MOZ_HEADLESS_HEIGHT=2432")
	var ln *net.UnixListener
	if bundled {
		l, remove, err := startIntegration()
		if err != nil {
			return nil, noop, err
		}
		defer remove()
		ln = l
		cmd.Env = append(cmd.Env, "PALLIDA_SOCKET="+l.Addr().String(), "PALLIDA_DOWNLOADS="+downloads)
	}
	if err := cmd.Start(); err != nil {
		return nil, noop, err
	}
	done := make(chan struct{})
	go func() { cmd.Wait(); close(done) }()
	var b *browser
	cleanup := func() {
		if b != nil {
			b.ws.SetWriteDeadline(time.Now().Add(time.Second))
			b.ws.WriteJSON(object{"id": b.id + 1, "method": "browser.close", "params": object{}})
			b.ws.Close()
			if b.native != nil {
				b.native.conn.Close()
			}
		} else {
			cmd.Process.Signal(syscall.SIGTERM)
		}
		select {
		case <-done:
		case <-time.After(5 * time.Second):
			cmd.Process.Kill()
			<-done
		}
		if b != nil {
			b.clearLinkedPDF()
		}
	}
	timeout := time.After(55 * time.Second)
	for {
		select {
		case <-ctx.Done():
			return nil, cleanup, ctx.Err()
		case <-done:
			return nil, cleanup, errors.New("browser quit")
		case <-timeout:
			return nil, cleanup, errors.New("browser timeout")
		case <-time.After(120 * time.Millisecond):
			data, err := os.ReadFile(serverPath)
			var srv struct {
				Port int `json:"ws_port"`
			}
			if err != nil || json.Unmarshal(data, &srv) != nil || srv.Port < 1024 || srv.Port > 65535 {
				continue
			}
			dialer := websocket.Dialer{HandshakeTimeout: 2 * time.Second}
			ws, _, err := dialer.DialContext(ctx, "ws://"+net.JoinHostPort("127.0.0.1", strconv.Itoa(srv.Port))+"/session", nil)
			if err != nil {
				continue
			}
			b = &browser{ctx: ctx, ws: ws, changed: make(chan struct{}, 1), firstDocument: make(chan struct{}, 1), responses: make(chan response, 2)}
			b.downloads = downloads
			b.links = make(chan linkSignal, 4)
			ws.SetReadLimit(96 << 20)
			go b.read()
			if ln != nil {
				b.native, err = connectIntegration(ctx, ln)
				if err != nil {
					return nil, cleanup, err
				}
			}
			return b, cleanup, nil
		}
	}
}

func (b *browser) read() {
	defer close(b.responses)
	for {
		var msg response
		if b.ws.ReadJSON(&msg) != nil {
			return
		}
		if msg.Method != "" {
			if msg.Method == "script.message" && msg.Params.Channel == "link" {
				select {
				case b.links <- linkSignal{msg.Params.Source.Context, msg.Params.Data.Value}:
				default: // Never block command replies on advisory feedback.
				}
				continue
			}
			if msg.Method == "browsingContext.domContentLoaded" {
				select {
				case b.firstDocument <- struct{}{}:
				default:
				}
			}
			select {
			case b.changed <- struct{}{}:
			default:
			}
			continue
		}
		select {
		case b.responses <- msg:
		case <-b.ctx.Done():
			return
		}
	}
}

// The reader also sees messages from background tabs. Only the engine
// goroutine can check the selected tab and send an update to the UI.
func (b *browser) linkFeedback(s linkSignal) {
	if s.context != b.tab {
		return
	}
	if b.onLink != nil {
		b.onLink(s.opening)
	}
	if s.opening && b.native != nil {
		// A data request can start before the click notification reaches us.
		// The acknowledgement above need not wait for the browser bridge.
		_, _ = b.native.call(b.ctx, command{Op: "linkActivated", Value: b.tab})
	}
}

type browserError string

const errDelayed browserError = "delayed browser reply"

func (e browserError) Error() string { return string(e) }
func (b *browser) call(method string, p object, out any) error {
	b.id++
	b.ws.SetWriteDeadline(time.Now().Add(4 * time.Second))
	if err := b.ws.WriteJSON(object{"id": b.id, "method": method, "params": p}); err != nil {
		return err
	}
	timeout := 30 * time.Second
	if method == "browsingContext.print" {
		timeout = 90 * time.Second
	}
	return b.awaitResponse(method, out, timeout)
}

func (b *browser) awaitResponse(method string, out any, timeout time.Duration) error {
	timer := time.NewTimer(timeout)
	defer timer.Stop()
	// Even a BiDi navigation with wait=none may not reply until HTTP
	// headers arrive. Service Stop on the separate browser chrome socket
	// while keeping this command's response in sequence.
	interrupt := b.interrupt
	if method == "browsingContext.setViewport" {
		// Startup sets the viewport before navigating to the home page.
		// Leave an early Stop queued for the navigation itself.
		interrupt = nil
	}
	var stopErr error
	stopped := false
	for {
		select {
		case signal := <-b.links:
			// A site's click handler can delay the input command's reply.
			b.linkFeedback(signal)
		case <-interrupt:
			// A tab switch can invalidate Stop. Always drain the outstanding
			// reply before reporting that error or starting another command.
			stopErr = b.stop()
			stopped = stopped || stopErr == nil
		case <-b.ctx.Done():
			return b.ctx.Err()
		case <-timer.C:
			// Expiring our wait does not cancel the operation in the browser.
			// A following read can recover the display without repeating input.
			if b.expired != 0 {
				return errors.New("browser requests timed out")
			}
			b.expired = b.id
			return errDelayed
		case r, ok := <-b.responses:
			if ok && b.expired != 0 && r.ID == b.expired {
				b.expired = 0
				continue
			}
			if !ok || r.ID != b.id {
				return errors.New("connection ended")
			}
			if r.Error != "" {
				if stopped && (method == "browsingContext.navigate" || method == "browsingContext.reload" || method == "browsingContext.traverseHistory") {
					return nil
				}
				return browserError(r.Error)
			}
			if out != nil {
				if err := json.Unmarshal(r.Result, out); err != nil {
					return err
				}
			}
			return stopErr
		}
	}
}
func (b *browser) stop() error {
	_, err := b.native.call(b.ctx, command{Op: "stop", Value: b.tab})
	if err == nil {
		// Gecko can keep the old picture visible with complete=false
		// after canceling the replacement request.
		b.readerStopped = true
	}
	select {
	case b.changed <- struct{}{}:
	default:
	}
	return err
}
func (b *browser) init() error {
	var session struct {
		Capabilities struct{ BrowserVersion string }
	}
	if err := b.call("session.new", object{"capabilities": object{"alwaysMatch": object{"acceptInsecureCerts": false, "unhandledPromptBehavior": "dismiss"}}}, &session); err != nil {
		return err
	}
	b.version = session.Capabilities.BrowserVersion
	if b.native != nil {
		info, err := b.native.call(b.ctx, command{Op: "startup"})
		if err != nil {
			return err
		}
		b.version, b.buildID = info.Version, info.Build
	}
	if _, err := b.current(); err != nil {
		return err
	}
	// The bundled controller can focus the original browser directly. Only
	// an unconfigured desktop browser needs a fresh tab to leave its URL bar.
	if b.native == nil {
		var foreground tabInfo
		if err := b.call("browsingContext.create", object{"type": "tab", "background": false}, &foreground); err != nil {
			return err
		}
		if err := b.call("browsingContext.close", object{"context": b.tab}, nil); err != nil {
			return err
		}
		b.known = map[string]bool{foreground.Context: true}
		b.tab = foreground.Context
		if err := b.call("browsingContext.activate", object{"context": b.tab}, nil); err != nil {
			return err
		}
	}
	if err := b.call("session.subscribe", object{"events": []string{"script.message", "browsingContext.load", "browsingContext.domContentLoaded", "browsingContext.contextCreated", "browsingContext.contextDestroyed", "browsingContext.navigationFailed"}}, nil); err != nil {
		return err
	}
	return b.call("script.addPreloadScript", object{"functionDeclaration": observer, "sandbox": "pallida", "arguments": []object{
		{"type": "channel", "value": object{"channel": "paint"}},
		{"type": "channel", "value": object{"channel": "link"}},
	}}, nil)
}

type tabInfo struct {
	Context string
	URL     string
}

func (b *browser) tabs() ([]tabInfo, error) {
	var tree struct{ Contexts []tabInfo }
	err := b.call("browsingContext.getTree", object{"maxDepth": 0}, &tree)
	if err == nil && len(tree.Contexts) == 0 {
		err = errors.New("no tab")
	}
	return tree.Contexts, err
}
func (b *browser) current() ([]tabInfo, error) {
	tabs, err := b.tabs()
	if err != nil {
		return nil, err
	}
	seen := make(map[string]bool, len(tabs))
	selected := b.tab
	for _, tab := range tabs {
		seen[tab.Context] = true
		if !b.known[tab.Context] {
			selected = tab.Context
		}
	}
	if !seen[selected] {
		selected = tabs[len(tabs)-1].Context
	}
	b.known = seen
	if selected != b.tab {
		if err = b.activate(selected); err != nil {
			return nil, err
		}
	}
	return tabs, nil
}
func (b *browser) viewport(w, h int, dpr float64) error {
	if w < 250 || w > 2160 || h < 100 || h > 2160 || dpr < 0.5 || dpr > 4 || float64(w*h)*dpr*dpr > 4100000 {
		return browserError("invalid viewport")
	}
	params := object{"context": b.tab}
	if b.native != nil {
		// With site zoom, BiDi waits for the unzoomed width to equal the
		// zoomed innerWidth. Size the browser element in chrome instead.
		r, err := b.native.call(b.ctx, command{Op: "viewport", Value: b.tab, W: w, H: h})
		if err != nil {
			return err
		}
		b.zoom = r.Zoom
	} else {
		params["viewport"] = object{"width": w, "height": h}
	}
	scale := zoomRatio(dpr, b.zoom)
	params["devicePixelRatio"] = scale
	err := b.call("browsingContext.setViewport", params, nil)
	if err == nil {
		b.width = w
		b.height = h
		b.scale = dpr
		b.rasterScale = scale
		b.cssWidth, b.cssHeight = 0, 0
	}
	return err
}

// Site zoom changes the CSS viewport inversely. Match the screenshot
// density to it so the display still receives the same number of pixels.
func zoomRatio(scale float64, zoom int) float64 {
	if zoom <= 0 {
		return scale
	}
	return scale * float64(zoom) / 100
}

// Gecko rounds the effective zoom to its layout units. At 170%, for
// example, a 720px viewport is 420 CSS pixels wide, not 424. Use the
// actual dimensions for input and to keep the same output resolution.
func (b *browser) syncRasterZoom(w, h int) error {
	if b.width == 0 || b.zoom <= 0 {
		return nil
	}
	scale := zoomRatio(b.scale, b.zoom)
	b.cssWidth, b.cssHeight = 0, 0
	// A resize or navigation may briefly report the old viewport.
	// Avoid adjusting density from an unrelated size.
	if w > 0 && h > 0 {
		x := b.scale * float64(b.width) / float64(w)
		y := b.scale * float64(b.height) / float64(h)
		if min(x, y) >= scale*0.97 && max(x, y) <= scale*1.03 {
			b.cssWidth, b.cssHeight = w, h
			scale = x
		}
	}
	if b.rasterScale == scale {
		return nil
	}
	err := b.call("browsingContext.setViewport", object{"context": b.tab, "devicePixelRatio": scale}, nil)
	if err == nil {
		b.rasterScale = scale
	}
	return err
}

// Resolve the most recent regular visit inside the browser. Places already
// excludes private visits and handles deletion. No second URL store is needed.
func (b *browser) startupPage(first command, home string) string {
	if validHome(first.Value) { // Explicit Retry or Open New Tab during recovery.
		return first.Value
	}
	switch first.Startup {
	case "blank":
		return defaultHome
	case "recent":
		if b.native == nil {
			return defaultHome
		}
		visits, err := b.native.call(b.ctx, command{Op: "history"})
		if err == nil && visits.Panel != nil && len(visits.Panel.Items) > 0 {
			page, err := b.native.call(b.ctx, command{Op: "openHistory", Value: visits.Panel.Items[0].Key})
			if err == nil && validURL(page.Link) {
				return page.Link
			}
		}
		return defaultHome
	}
	return home
}

func (b *browser) openHome(home string) error {
	if home == defaultHome {
		return b.call("browsingContext.navigate", object{"context": b.tab, "url": defaultHome, "wait": "none"}, nil)
	}
	return b.navigate(home)
}
func (b *browser) navigate(address string) error {
	if !validURL(address) {
		return browserError("invalid address")
	}
	return b.call("browsingContext.navigate", object{"context": b.tab, "url": address, "wait": "none"}, nil)
}
func (b *browser) actions(source object) error {
	if b.native != nil {
		b.native.inputAt = time.Now().UnixMilli()
	}
	return b.call("input.performActions", object{"context": b.tab, "actions": []object{source}}, nil)
}

var special = map[string]string{
	"Backspace": "\ue003", "Tab": "\ue004", "Enter": "\ue007", "Esc": "\ue00c", "PageUp": "\ue00e", "PageDown": "\ue00f",
	"End": "\ue010", "Home": "\ue011", "Left": "\ue012", "Up": "\ue013", "Right": "\ue014", "Down": "\ue015", "Delete": "\ue017",
}

func (b *browser) key(value string) error {
	shift := strings.HasPrefix(value, "Shift+")
	if shift {
		value = strings.TrimPrefix(value, "Shift+")
		switch value {
		case "Space":
			value = " "
		case "Tab", "Left", "Right", "Up", "Down", "Home", "End":
		default:
			return browserError("invalid key")
		}
	}
	if k, ok := special[value]; ok {
		value = k
	}
	if len([]rune(value)) != 1 {
		return browserError("invalid key")
	}
	keys := []object{{"type": "keyDown", "value": value}, {"type": "keyUp", "value": value}}
	if shift {
		keys = append([]object{{"type": "keyDown", "value": "\ue008"}}, keys...)
		keys = append(keys, object{"type": "keyUp", "value": "\ue008"})
	}
	return b.actions(object{"type": "key", "id": "keyboard", "actions": keys})
}
func (b *browser) apply(cmd command, home string) error {
	// The frame fills the display, while WebDriver accepts CSS pixels in
	// the zoomed viewport. Device-pixel ratio does not enter this mapping.
	pos := func(v float64, n, measured int) int {
		if measured > 0 {
			n = measured
		} else if b.zoom > 0 {
			n = (n*100 + b.zoom/2) / b.zoom
		}
		return min(n-1, max(0, int(v*float64(n))))
	}
	switch cmd.Op {
	case "fit":
		b.siteScale = cmd.Value == "site"
		return nil
	case "start", "size":
		if err := b.viewport(cmd.W, cmd.H, cmd.Scale); err != nil {
			return err
		}
		b.renderPercent = cmd.RenderPercent
		if cmd.Op == "start" {
			return b.openHome(home)
		}
		if cmd.Value == "input" {
			// Keep a focused field visible above the touch keyboard.
			return b.call("script.evaluate", object{
				"target": object{"context": b.tab, "sandbox": "pallida"}, "awaitPromise": false,
				"expression": `(() => {
                    const e = document.activeElement
                    if (e && (e.isContentEditable || e.matches("input,textarea")))
                        e.scrollIntoView({block:"nearest",behavior:"instant"})
                })()`}, nil)
		}
		return nil
	case "home":
		return b.openHome(home)
	case "go":
		return b.navigate(parseAddress(cmd.Value))
	case "stop":
		return b.stop()
	case "reload":
		return b.call("browsingContext.reload", object{"context": b.tab, "wait": "none"}, nil)
	case "back", "forward":
		delta := 1
		if cmd.Op == "back" {
			delta = -1
		}
		return b.call("browsingContext.traverseHistory", object{"context": b.tab, "delta": delta}, nil)
	case "newTab", "privateTab", "normalTab", "switchTab", "closeTab", "nextTab":
		return b.changeTab(cmd)
	case "key":
		return b.key(cmd.Value)
	case "pan":
		if cmd.DX == 0 {
			return nil
		}
		_, err := b.pan(cmd.X, cmd.Y, cmd.DX)
		return err
	case "tap":
		b.readerStopped = false
		return b.actions(object{"type": "pointer", "id": "pen", "parameters": object{"pointerType": "mouse"}, "actions": []object{
			{"type": "pointerMove", "x": pos(cmd.X, b.width, b.cssWidth), "y": pos(cmd.Y, b.height, b.cssHeight), "duration": 0},
			{"type": "pointerDown", "button": 0}, {"type": "pointerUp", "button": 0}}})
	case "scroll":
		return b.scroll(pos(cmd.X, b.width, b.cssWidth), pos(cmd.Y, b.height, b.cssHeight), max(-b.height, min(b.height, cmd.Delta)))
	case "paint":
		return nil
	}
	return browserError("unknown command")
}
