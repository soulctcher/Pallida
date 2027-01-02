// SPDX-License-Identifier: MPL-2.0

package main

import (
	"encoding/json"
	"net/url"
	"os"
	"path/filepath"
	"strings"
)

const defaultHome = "about:blank"
const defaultLayout = "back,forward,reload,home,address,keyboard"

type preferences struct {
	SuggestHistory   bool   `json:"suggestHistory"`
	SuggestBookmarks bool   `json:"suggestBookmarks"`
	AutofillAddress  bool   `json:"autofillAddress"`
	AddressSearch    bool   `json:"addressSearch"`
	Search           string `json:"search"`
	Home             string `json:"home"`
	Startup          string `json:"startup"`
	Layout           string `json:"layout"`
	Bar              bool   `json:"bar"`
	StatusBar        bool   `json:"statusBar"`
	Clock            string `json:"clock"`
	Developer        bool   `json:"developer"`
	Renderer         string `json:"renderer"`
	ShowLoad         bool   `json:"showLoad"`
	ShowRender       bool   `json:"showRender"`
	ShowTotal        bool   `json:"showTotal"`
	ShowQuality      bool   `json:"showQuality"`
	ShowResolution   bool   `json:"showResolution"`
	ShowZoom         bool   `json:"showZoom"`
	JPEGQuality      int    `json:"jpegQuality"`
	CustomJPEG       int    `json:"customJPEG,omitempty"`
	RenderPercent    int    `json:"renderPercent"`
	Folder           string `json:"folder"`
	FolderName       string `json:"folderName,omitempty"`
}

// Only Home can request a local blank page. Links and typed addresses stay HTTPS-only.
func validHome(address string) bool {
	return address == defaultHome || validURL(address)
}

// Keep navigation and search separate. Never send rejected URLs, credentials
// or privileged browser addresses to a search provider.
var engines = map[string]string{
	"Google":     "https://www.google.com/search?q=",
	"Bing":       "https://www.bing.com/search?q=",
	"DuckDuckGo": "https://duckduckgo.com/?q=",
	"Brave":      "https://search.brave.com/search?q=",
	"Startpage":  "https://www.startpage.com/sp/search?query=",
	"Wikipedia":  "https://en.wikipedia.org/wiki/Special:Search?search=",
}

func location(raw, provider string) string {
	text := strings.TrimSpace(raw)
	if text == "" || len(text) > 2048 || strings.ContainsAny(text, "\r\n\t\\") {
		return ""
	}
	host, _, _ := strings.Cut(text, "/")
	if strings.Contains(text, "://") || !strings.Contains(text, " ") &&
		(strings.ContainsAny(host, ".:@") || strings.ContainsAny(text, "/?#") || text == "localhost") {
		address := parseAddress(text)
		if validURL(address) && !strings.ContainsAny(text, " ") {
			return address
		}
		return ""
	}
	first, _, _ := strings.Cut(text, " ")
	if strings.ContainsAny(first, ":@") || strings.Contains(text, "://") || engines[provider] == "" {
		return ""
	}
	address := engines[provider] + url.QueryEscape(text)
	if !validURL(address) {
		return ""
	}
	return address
}

func validLayout(layout string) bool {
	keys := strings.Split(layout, ",")
	if len(keys) > 11 {
		return false
	}
	seen := make(map[string]bool)
	for _, item := range keys {
		switch item {
		case "divider", "space":
			continue
		case "address", "back", "forward", "reload", "home", "keyboard", "tabs", "bookmarks", "history", "downloads", "print", "private", "new", "full", "settings":
			if seen[item] {
				return false
			}
			seen[item] = true
		default:
			return false
		}
	}
	return seen["address"]
}

// Zero selects the automatic zoom-dependent quality.
func validJPEGQuality(q int) bool {
	return q >= 0 && q <= 100
}

func customQuality(q int) bool {
	return validJPEGQuality(q) && q != 0 && q != 50 && q != 75 && q != 93 && q != 100
}

func validRenderPercent(percent int) bool {
	switch percent {
	case 0, 33, 50, 75, 100:
		return true
	}
	return false
}

func loadPreferences(dir, home string) preferences {
	// Older interface files have no address bar preferences.
	pref := preferences{SuggestHistory: true, SuggestBookmarks: true, AutofillAddress: true, AddressSearch: true, StatusBar: true}
	if data, err := os.ReadFile(filepath.Join(dir, "interface.json")); err == nil {
		json.Unmarshal(data, &pref)
		// The two-timer preview saved enabled defaults even without a choice.
		// Require explicit opt-in to the new definitions on those installs.
		var saved struct{ ShowTotal *bool }
		if !pref.Developer || json.Unmarshal(data, &saved) != nil || saved.ShowTotal == nil {
			pref.ShowLoad, pref.ShowRender, pref.ShowTotal = false, false, false
		}
	}
	if !validLayout(pref.Layout) {
		pref.Layout = defaultLayout
	}
	// Older builds omitted the default renderer and offered a comparison
	// experiment. Neither is an explicit choice of Compatibility mode.
	if pref.Renderer != "standard" {
		pref.Renderer = "native"
	}
	if pref.Startup != "recent" && pref.Startup != "blank" {
		pref.Startup = "home"
	}
	if pref.Clock != "24h" && pref.Clock != "off" {
		pref.Clock = "12h"
	}
	if !pref.Developer {
		pref.ShowQuality, pref.ShowResolution, pref.ShowZoom = false, false, false
	}
	if !validJPEGQuality(pref.JPEGQuality) {
		pref.JPEGQuality = 0
	}
	if customQuality(pref.JPEGQuality) {
		pref.CustomJPEG = pref.JPEGQuality
	} else if !customQuality(pref.CustomJPEG) {
		pref.CustomJPEG = 0
	}
	if !validRenderPercent(pref.RenderPercent) {
		pref.RenderPercent = 0
	}
	if engines[pref.Search] == "" {
		pref.Search = "Google"
	}
	pref.Home = home
	return pref
}
func atomicFile(name string, data []byte) error {
	f, e := os.CreateTemp(filepath.Dir(name), ".settings-")
	if e != nil {
		return e
	}
	defer os.Remove(f.Name())
	_, e = f.Write(data)
	if e == nil {
		e = f.Sync()
	}
	err := f.Close()
	if e != nil {
		return e
	}
	if err != nil {
		return err
	}
	return os.Rename(f.Name(), name)
}
func (p *preferences) save(dir string, cmd command) update {
	next := *p
	var err error
	if cmd.Op == "saveHome" {
		next.Home = defaultHome
		if cmd.Value != defaultHome {
			next.Home = parseAddress(cmd.Value)
		}
		if !validHome(next.Home) || strings.ContainsAny(next.Home, "?#") {
			return update{Error: "Enter an HTTPS home address without credentials, a query or a fragment."}
		}
		err = atomicFile(filepath.Join(dir, "home"), []byte(next.Home+"\n"))
	} else {
		switch cmd.Op {
		case "setStartup":
			if cmd.Value != "home" && cmd.Value != "recent" && cmd.Value != "blank" {
				return update{Error: "Choose what to open at startup."}
			}
			next.Startup = cmd.Value
		case "setClock":
			if cmd.Value != "12h" && cmd.Value != "24h" && cmd.Value != "off" {
				return update{Error: "Choose a clock format or turn the clock off."}
			}
			next.Clock = cmd.Value
		case "setRenderer":
			if cmd.Value != "standard" && cmd.Value != "native" {
				return update{Error: "Choose Paper or Compatibility."}
			}
			next.Renderer = cmd.Value
		case "setRenderPercent":
			if !validRenderPercent(cmd.Delta) {
				return update{Error: "Choose a listed render resolution."}
			}
			next.RenderPercent = cmd.Delta
		case "setJPEGQuality":
			if !validJPEGQuality(cmd.Delta) || cmd.Value == "custom" && cmd.Delta == 0 {
				return update{Error: "Enter a whole number from 1 to 100."}
			}
			next.JPEGQuality = cmd.Delta
			if customQuality(cmd.Delta) {
				next.CustomJPEG = cmd.Delta
			}
		case "setDisplay":
			if cmd.Fields == nil || (cmd.Value != "on" && cmd.Value != "off") {
				return update{Error: "Choose a display setting."}
			}
			on := cmd.Value == "on"
			switch {
			case cmd.Fields.Name == "statusBar":
				next.StatusBar = on
			case cmd.Fields.Name == "developer":
				next.Developer = on
				if !on {
					next.ShowLoad, next.ShowRender, next.ShowTotal = false, false, false
					next.ShowQuality, next.ShowResolution, next.ShowZoom = false, false, false
				}
			case next.Developer && cmd.Fields.Name == "showQuality":
				next.ShowQuality = on
			case next.Developer && cmd.Fields.Name == "showResolution":
				next.ShowResolution = on
			case next.Developer && cmd.Fields.Name == "showZoom":
				next.ShowZoom = on
			case next.Developer && cmd.Fields.Name == "showLoad":
				next.ShowLoad = on
			case next.Developer && cmd.Fields.Name == "showRender":
				next.ShowRender = on
			case next.Developer && cmd.Fields.Name == "showTotal":
				next.ShowTotal = on
			default:
				return update{Error: "Unknown display setting."}
			}
		case "setAddressOption":
			if cmd.Fields == nil || (cmd.Value != "on" && cmd.Value != "off") {
				return update{Error: "Choose an address bar setting."}
			}
			on := cmd.Value == "on"
			switch cmd.Fields.Name {
			case "suggestHistory":
				next.SuggestHistory = on
			case "suggestBookmarks":
				next.SuggestBookmarks = on
			case "autofillAddress":
				next.AutofillAddress = on
			case "addressSearch":
				next.AddressSearch = on
			default:
				return update{Error: "Unknown address bar setting."}
			}
		case "saveSearch":
			if engines[cmd.Value] == "" {
				return update{Error: "Choose a search engine."}
			}
			next.Search = cmd.Value
		case "saveLayout":
			if !validLayout(cmd.Value) {
				return update{Error: "Keep the address field and use at most 11 items."}
			}
			next.Layout = cmd.Value
		case "setBar":
			next.Bar = cmd.Value == "on"
		case "saveFolder":
			if cmd.Value != "" && cmd.Value != "root" && !isID(cmd.Value) {
				return update{Error: "Choose a folder again."}
			}
			next.Folder = cmd.Value
		default:
			return update{Error: "Unknown preference."}
		}
		copy := next
		copy.Home = ""
		copy.FolderName = ""
		data, _ := json.Marshal(copy)
		err = atomicFile(filepath.Join(dir, "interface.json"), data)
	}
	if err != nil {
		return update{Error: "Could not save this setting."}
	}
	*p = next
	return update{Status: cmd.Op, Options: p}
}
