// SPDX-License-Identifier: MPL-2.0

package main

import (
	"bufio"
	"context"
	"encoding/json"
	"errors"
	"net"
	"os"
	"path/filepath"
	"runtime"
	"strconv"
	"time"
)

const appVersion = "0.8.0-beta.1"

type appInfo struct {
	Version string `json:"version"`
	Arch    string `json:"arch"`
}
type loginPrompt struct {
	Key    string `json:"key"`
	Origin string `json:"origin"`
	Change bool   `json:"change"`
}
type bookmark struct {
	Depth  int    `json:"depth,omitempty"`
	Folder bool   `json:"folder,omitempty"`
	Icon   string `json:"icon,omitempty"`
	Tags   string `json:"tags,omitempty"`
	Parent string `json:"parent,omitempty"`
	Guid   string `json:"guid"`
	Title  string `json:"title"`
	Host   string `json:"host"`
}
type bookmarks struct {
	Folder      string     `json:"folder,omitempty"`
	Parent      string     `json:"parent,omitempty"`
	Name        string     `json:"name,omitempty"`
	FolderPage  int        `json:"folderPage"`
	FolderTotal int        `json:"folderTotal"`
	Folders     []bookmark `json:"folders,omitempty"`
	Items       []bookmark `json:"items"`
	Page        int        `json:"page"`
	Total       int        `json:"total"`
}
type bookmarkEdit struct {
	Location string `json:"location,omitempty"`
	Parent   string `json:"parent,omitempty"`
	Tags     string `json:"tags,omitempty"`
	Folder   bool   `json:"folder,omitempty"`
	Count    int    `json:"count,omitempty"`
	Guid     string `json:"guid"`
	Address  string `json:"address"`
	Name     string `json:"name"`
}
type loginLabel struct {
	Key    string `json:"key"`
	Origin string `json:"origin"`
	Name   string `json:"name"`
	Long   bool   `json:"long"`
}
type privacy struct {
	Download  string   `json:"download,omitempty"`
	Locations []string `json:"locations,omitempty"`
	AskWhere  bool     `json:"askWhere,omitempty"`
	Domain    string   `json:"domain"`
	Key       string   `json:"key"`
	Cookies   int      `json:"cookies"`
	Saving    bool     `json:"saving"`
	Autofill  bool     `json:"autofill"`
}
type passwordSettings struct {
	Items  []loginLabel `json:"items"`
	Page   int          `json:"page"`
	Origin string       `json:"origin"`
	Count  int          `json:"count"`
	Ask    bool         `json:"ask"`
	Saving bool         `json:"saving"`
	Key    string       `json:"key"`
}
type nativeReply struct {
	Identity                                 *siteIdentity
	Matches                                  *matchCount
	State                                    *pageState
	Zoom                                     int
	Download                                 *record
	Panel                                    *records
	Tabs                                     []tabLabel
	Tab                                      string
	Edit                                     *bookmarkEdit
	Settings                                 *privacy
	Passwords                                *passwordSettings
	ID                                       int
	Version, Build, Event, Error, Guid, Link string
	Login                                    *loginPrompt
	List                                     *bookmarks
}

// One private socket per process. The browser parent process alone connects,
// before opening any web page. No shared port, filesystem inbox or polling.
type integration struct {
	conn     *net.UnixConn
	id       int
	inputAt  int64
	events   chan update
	progress chan struct{}
	replies  chan nativeReply
}

func startIntegration() (*net.UnixListener, func(), error) {
	dir, err := os.MkdirTemp("", "pallida-ui-")
	if err != nil {
		return nil, nil, err
	}
	listen, err := net.ListenUnix("unix", &net.UnixAddr{Name: filepath.Join(dir, "browser.sock"), Net: "unix"})
	if err != nil {
		os.RemoveAll(dir)
		return nil, nil, err
	}
	return listen, func() { listen.Close(); os.RemoveAll(dir) }, nil
}

func connectIntegration(ctx context.Context, ln *net.UnixListener) (*integration, error) {
	ln.SetDeadline(time.Now().Add(8 * time.Second))
	conn, err := ln.AcceptUnix()
	if err != nil {
		return nil, err
	}
	ln.Close()
	conn.SetReadDeadline(time.Now().Add(3 * time.Second))
	scan := bufio.NewScanner(conn)
	scan.Buffer(make([]byte, 65536), 256*1024)
	var hello nativeReply
	if !scan.Scan() || json.Unmarshal(scan.Bytes(), &hello) != nil || hello.Event != "ready" {
		conn.Close()
		return nil, errors.New("browser integration unavailable")
	}
	conn.SetReadDeadline(time.Time{})
	n := &integration{conn: conn, events: make(chan update, 8), progress: make(chan struct{}, 1), replies: make(chan nativeReply, 1)}
	go n.read(ctx, scan)
	return n, nil
}

func (n *integration) read(ctx context.Context, scan *bufio.Scanner) {
	defer close(n.replies)
	defer close(n.events)
	for scan.Scan() {
		var msg nativeReply
		if json.Unmarshal(scan.Bytes(), &msg) != nil {
			return
		}
		if msg.Event != "" {
			if msg.Event == "loadChanged" {
				// Only the latest state matters. Never block command replies.
				select {
				case n.progress <- struct{}{}:
				default:
				}
				continue
			}
			if msg.Event == "downloadChanged" {
				// Coalesce progress when the UI is busy. Keep room for login
				// decisions and command replies during download restoration.
				if len(n.events) == 0 {
					n.events <- update{Status: msg.Event}
				}
				continue
			}
			if msg.Event != "login" && msg.Event != "dismiss" && msg.Event != "chooseDownload" {
				continue
			}
			select {
			case n.events <- update{Status: msg.Event, Login: msg.Login, Download: msg.Download}:
			case <-ctx.Done():
				return
			}
		} else {
			select {
			case n.replies <- msg:
			case <-ctx.Done():
				return
			}
		}
	}
}

func (n *integration) call(ctx context.Context, cmd command) (nativeReply, error) {
	var empty nativeReply
	if n == nil {
		return empty, browserError("library unavailable")
	}
	n.id++
	// Forward only editor fields and handles required by the selected action.
	req := object{"id": n.id, "op": cmd.Op}
	switch cmd.Op {
	case "viewport":
		req["value"], req["width"], req["height"] = cmd.Value, cmd.W, cmd.H
	case "fetchPDF":
		// Only the engine supplies these, from the held link and a fresh
		// private staging directory. There is no UI-supplied path.
		if cmd.Fields == nil || cmd.Fields.Name == "" || len(cmd.Value) > 2048 {
			return empty, browserError("invalid address")
		}
		req["value"], req["target"] = cmd.Value, cmd.Fields.Name
	case "pollPDF", "cancelPDF":
	case "suggest":
		if cmd.Fields == nil || len(cmd.Value) == 0 || len(cmd.Value) > 512 {
			return empty, browserError("invalid selection")
		}
		req["value"] = cmd.Value
		req["fields"] = fields{History: cmd.Fields.History, Bookmarks: cmd.Fields.Bookmarks}
	case "linkActivated":
		req["value"] = cmd.Value
		req["since"] = n.inputAt
	case "find", "endFind", "zoom", "identity", "tracking", "resetPermissions", "saveDestination", "moveDownload",
		"bookmarks", "addFolder", "addBookmark", "editFolder", "removeFolder", "moveBookmark", "removeBookmark", "editBookmark":
		if len(cmd.Value) > 512 || cmd.Delta < -1 || cmd.Delta > 1000000 {
			return empty, browserError("invalid selection")
		}
		if f := cmd.Fields; f != nil {
			if len(f.Name) > 1024 || len(f.Address) > 2048 || len(f.Query) > 512 || len(f.Tags) > 1024 || len(f.Folder) > 128 || len(f.Parent) > 64 || len(f.Sort) > 24 || f.Secret != "" {
				return empty, browserError("library save")
			}
			if (cmd.Op == "addBookmark" || cmd.Op == "editBookmark") && !validURL(f.Address) {
				return empty, browserError("library address")
			}
			req["fields"] = f
		}
		req["value"] = cmd.Value
	case "addLogin", "editLogin", "cookiePolicy", "clearData":
		f := cmd.Fields
		if f == nil || len(f.Name) > 1024 || len(f.Address) > 2048 || len(f.Secret) > 2048 {
			return empty, browserError("library save")
		}
		if cmd.Op == "addLogin" {
			if !validURL(f.Address) {
				return empty, browserError("library address")
			}
		}
		req["fields"] = f
		fallthrough
	case "stop", "getBookmark", "openBookmark", "openSuggestion", "acceptLogin", "declineLogin", "askOn", "askOff", "removeLogin", "autofill", "saving":
		if len(cmd.Value) > 64 {
			return empty, browserError("invalid selection")
		}
		req["value"] = cmd.Value
	case "bookmark", "star", "startup", "passwords", "settings", "tabInfo", "pageState", "trimMemory", "privateTab", "normalTab", "clearDownloads":
	case "history", "openHistory", "removeHistory", "downloads", "pauseDownload", "resumeDownload", "cancelDownload", "forgetDownload", "deleteDownload", "viewDownload", "importDownload", "startDownload":
		if len(cmd.Value) > 2048 || (cmd.Op == "startDownload" && !validURL(cmd.Value)) {
			return empty, browserError("invalid address")
		}
		req["value"] = cmd.Value
	default:
		return empty, browserError("unknown command")
	}
	req["delta"] = cmd.Delta
	n.conn.SetWriteDeadline(time.Now().Add(time.Second))
	if err := json.NewEncoder(n.conn).Encode(req); err != nil {
		return empty, browserError("library unavailable")
	}
	timer := time.NewTimer(14 * time.Second)
	defer timer.Stop()
	for {
		select {
		case <-ctx.Done():
			return empty, ctx.Err()
		case <-timer.C:
			return empty, browserError("library unavailable")
		case r, ok := <-n.replies:
			if !ok {
				return empty, browserError("library unavailable")
			}
			if r.ID != n.id {
				continue
			}
			if r.Error != "" {
				return empty, browserError("library " + r.Error)
			}
			return r, nil
		}
	}
}

func (b *browser) library(cmd command) (update, error) {
	var u update
	if cmd.Op == "info" {
		u.Status = "info"
		u.Info = &appInfo{Version: appVersion, Arch: runtime.GOARCH + " · " + strconv.Itoa(strconv.IntSize) + "-bit"}
		return u, nil
	}
	r, err := b.native.call(b.ctx, cmd)
	if err != nil {
		return u, err
	}
	switch cmd.Op {
	case "settings", "cookiePolicy", "saving", "autofill", "clearData", "saveDestination":
		return update{Status: cmd.Op, Settings: r.Settings}, nil
	case "getBookmark":
		return update{Status: "getBookmark", Edit: r.Edit}, nil
	case "passwords", "askOn", "askOff", "addLogin", "editLogin", "removeLogin":
		return update{Status: "passwords", Passwords: r.Passwords}, nil
	case "openBookmark":
		return update{Status: "loading"}, b.navigate(r.Link)
	case "acceptLogin":
		return update{Status: "savedLogin"}, nil
	case "declineLogin":
		return update{Status: "dismiss"}, nil
	case "bookmark", "bookmarks", "removeBookmark", "editBookmark", "addBookmark", "addFolder", "editFolder", "removeFolder", "moveBookmark":
		b.star = r.Guid
		u.Status = cmd.Op
		u.List = r.List
		u.Star = b.star
	}
	return u, nil
}
