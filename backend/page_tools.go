// SPDX-License-Identifier: MPL-2.0
package main

import (
	_ "embed"
	"encoding/json"
	"math"
	"net/url"
	"path"
	"strings"
)

type pageState struct {
	Timing                      *pageTiming
	Loading                     bool
	ID, URL, Security, Document string
	Zoom                        int
}
type siteIdentity struct {
	Host        string   `json:"host"`
	Document    string   `json:"document"`
	Secure      bool     `json:"secure"`
	CanProtect  bool     `json:"canProtect"`
	Protection  bool     `json:"protection"`
	Permissions []string `json:"permissions"`
	Issuer      string   `json:"issuer"`
	Subject     string   `json:"subject"`
	Validity    string   `json:"validity"`
	Protocol    string   `json:"protocol"`
	Cipher      string   `json:"cipher"`
	Fingerprint string   `json:"fingerprint"`
}
type matchCount struct {
	Current int  `json:"current"`
	Total   int  `json:"total"`
	Limit   int  `json:"limit"`
	Wrapped bool `json:"wrapped"`
}

type pageContext struct {
	Link      string `json:"link,omitempty"`
	PDFName   string `json:"pdfName,omitempty"`
	Image     string `json:"image,omitempty"`
	Text      string `json:"text,omitempty"`
	Selection string `json:"selection,omitempty"`
}

type contextTarget struct {
	tab, document, link, image, title, pdfName string
}

// A name or MIME hint identifies a candidate, not proof of a PDF.
func pdfLinkName(link, suggested string) string {
	if !validURL(link) {
		return ""
	}
	u, _ := url.Parse(link)
	for _, value := range []string{u.Path, suggested} {
		name := path.Base(strings.ReplaceAll(value, "\\", "/"))
		if len(name) > 4 && strings.EqualFold(path.Ext(name), ".pdf") {
			return pdfTitle(name) + ".pdf"
		}
	}
	return ""
}

//go:embed hit.js
var hitScript string

// Hit-test in a separate script realm. Keep link queries in the controller
// until the user explicitly requests a copy or chooses to save the URL.
func (b *browser) hit(cmd command) (update, error) {
	b.target = nil
	var result struct{ Result struct{ Value string } }
	number := func(x float64) object { return object{"type": "number", "value": math.Max(0, math.Min(1, x))} }
	err := b.call("script.callFunction", object{"functionDeclaration": hitScript, "target": object{"context": b.tab, "sandbox": "pallida"},
		"arguments": []object{number(cmd.X), number(cmd.Y)}, "awaitPromise": false}, &result)
	if err != nil {
		return update{}, err
	}
	var raw pageContext
	if json.Unmarshal([]byte(result.Result.Value), &raw) != nil {
		return update{}, browserError("library changed")
	}
	safe := func(address string) (string, string) {
		if !validURL(address) {
			return "", ""
		}
		u, _ := url.Parse(address)
		return address, u.Host
	}
	link, lhost := safe(raw.Link)
	image, ihost := safe(raw.Image)
	name := pdfLinkName(link, raw.PDFName)
	b.target = &contextTarget{tab: b.tab, document: cmd.Value, link: link, image: image, title: raw.Text, pdfName: name}
	return update{Status: "context", Context: &pageContext{Link: lhost, Image: ihost, Text: raw.Text, Selection: raw.Selection, PDFName: name}}, nil
}

func (b *browser) targetAction(cmd command) (update, error) {
	if cmd.Fields == nil {
		return update{}, browserError("library changed")
	}
	kind := cmd.Fields.Name
	var address, title string
	switch kind {
	case "bookmark", "history":
		op := "openBookmark"
		if kind == "history" {
			op = "openHistory"
		}
		r, err := b.native.call(b.ctx, command{Op: op, Value: cmd.Fields.Address})
		if err != nil {
			return update{}, err
		}
		address = r.Link
	case "tab":
		tabs, err := b.tabs()
		if err != nil {
			return update{}, err
		}
		for _, tab := range tabs {
			if tab.Context == cmd.Fields.Address {
				address = tab.URL
				break
			}
		}
		if cmd.Value == "duplicate" && validURL(address) {
			if err = b.activate(cmd.Fields.Address); err != nil {
				return update{}, err
			}
		}
	case "link", "image", "page":
		r, err := b.native.call(b.ctx, command{Op: "pageState"})
		if err != nil {
			return update{}, err
		}
		s := r.State
		if s == nil || s.ID != b.tab || s.Document == "" {
			return update{}, browserError("library changed")
		}
		if kind == "page" {
			if s.Document != cmd.Fields.Address {
				return update{}, browserError("library changed")
			}
			address = s.URL
		} else {
			if b.target == nil || b.target.tab != s.ID || b.target.document != s.Document {
				return update{}, browserError("library changed")
			}
			address, title = b.target.link, b.target.title
			if kind == "image" {
				address = b.target.image
			}
			b.target = nil
		}
	}
	if !validURL(address) {
		return update{}, browserError("invalid address")
	}
	switch cmd.Value {
	case "copy":
		return update{Status: "copied", Copy: address}, nil
	case "download":
		return b.tools(command{Op: "startDownload", Value: address})
	case "bookmark":
		if strings.TrimSpace(title) == "" {
			title = ""
		}
		return b.library(command{Op: "addBookmark", Fields: &fields{Name: title, Address: address}})
	case "new", "private", "duplicate":
		op := "newTab"
		if cmd.Value == "private" {
			op = "privateTab"
		}
		if err := b.changeTab(command{Op: op}); err != nil {
			return update{}, err
		}
	case "open":
	default:
		return update{}, browserError("library changed")
	}
	return update{Status: "loading"}, b.navigate(address)
}

func (b *browser) pageTool(cmd command) (update, error) {
	if cmd.Op == "context" {
		return b.hit(cmd)
	}
	if cmd.Op == "target" {
		return b.targetAction(cmd)
	}
	pinch := cmd.Op == "zoom" && cmd.Value == "pinch" && cmd.X >= 0 && cmd.X <= 1 && cmd.Y >= 0 && cmd.Y <= 1
	target := object{"context": b.tab, "sandbox": "pallida"}
	if pinch {
		// Keep the reference inside the isolated realm for this document.
		// If the page navigates, the old anchor cannot scroll the next page.
		number := func(x float64) object { return object{"type": "number", "value": x} }
		err := b.call("script.callFunction", object{"target": target, "functionDeclaration": pinchAnchor,
			"arguments": []object{number(cmd.X), number(cmd.Y)}, "awaitPromise": false}, nil)
		if err != nil {
			return update{}, err
		}
	}
	r, err := b.native.call(b.ctx, cmd)
	if err != nil {
		return update{}, err
	}
	if cmd.Op == "zoom" && r.Zoom > 0 {
		b.zoom = r.Zoom
		if pinch {
			// FullZoom has already succeeded. An anchor may disappear during
			// reflow, so positioning is best effort.
			_ = b.call("script.evaluate", object{"target": target, "expression": `globalThis.restorePinch?.(); delete globalThis.restorePinch`, "awaitPromise": false}, nil)
		}
	}
	if cmd.Op == "tracking" {
		return update{Status: "loading"}, nil
	}
	return update{Status: cmd.Op, Matches: r.Matches, Zoom: r.Zoom, Identity: r.Identity, Settings: r.Settings}, nil
}

// A responsive page can change line breaks and element sizes during zoom.
// Anchor to a fraction of the element under the pinch, then scroll its
// nearest scrollable container to keep that point under the same fingers.
const pinchAnchor = `(x,y) => {
  delete globalThis.restorePinch
  const px = x*innerWidth, py = y*innerHeight
  const el = document.elementFromPoint(px,py)
  if (!el) return
  const r = el.getBoundingClientRect()
  if (!r.width || !r.height) return
  const fx = (px-r.left)/r.width, fy = (py-r.top)/r.height
  globalThis.restorePinch = () => {
    if (!el.isConnected) return
    const a = el.getBoundingClientRect()
    let left = a.left+fx*a.width-x*innerWidth
    let top = a.top+fy*a.height-y*innerHeight
    for (let p=el; p && p!==document.scrollingElement; p=p.parentElement) {
      const style=getComputedStyle(p)
      if (style.position==="fixed") return
      if (p===el) continue
      if (p.scrollWidth>p.clientWidth && /auto|scroll/.test(style.overflowX)) {
        p.scrollBy({left,behavior:"instant"})
        left=0
      }
      if (p.scrollHeight>p.clientHeight && /auto|scroll/.test(style.overflowY)) {
        p.scrollBy({top,behavior:"instant"})
        top=0
      }
    }
    window.scrollBy({left,top,behavior:"instant"})
  }
}`
