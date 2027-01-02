// SPDX-License-Identifier: MPL-2.0
package main

import (
	"bytes"
	_ "embed"
	"encoding/base64"
	"encoding/json"
	"strings"
)

//go:embed scene_print.js
var composeSheet string

// Re-check the displayed scene immediately before exporting. Reusing a
// previous tab's data or silently substituting a bitmap would be surprising.
func (b *browser) printScene(key string) (update, error) {
	fail := browserError("scene")
	if b.renderer != "native" || key == "" {
		return update{}, fail
	}
	tabs, err := b.current()
	var msg update
	if err != nil || b.describeTabs(tabs, &msg) != nil {
		return update{}, fail
	}
	s, _ := b.buildScene(&msg, "", nil)
	if !s.printable() || s.Key != key {
		return update{}, fail
	}
	title := "Visible area"
	for _, item := range msg.TabList {
		if item.ID == b.tab && item.Title != "" {
			title = item.Title
			break
		}
	}
	data, err := json.Marshal(s)
	if err != nil {
		return update{}, fail
	}
	var sheet struct{ Context string }
	if err = b.call("browsingContext.create", object{"type": "tab", "background": true}, &sheet); err != nil || sheet.Context == "" || sheet.Context == b.tab {
		return update{}, fail
	}
	defer b.call("browsingContext.close", object{"context": sheet.Context}, nil)
	var ready struct{ Result struct{ Value bool } }
	err = b.call("script.callFunction", object{
		"functionDeclaration": composeSheet, "awaitPromise": true,
		"target":    object{"context": sheet.Context, "sandbox": "pallida"},
		"arguments": []object{{"type": "string", "value": string(data)}},
	}, &ready)
	if err != nil || !ready.Result.Value {
		return update{}, fail
	}
	var doc struct{ Data string }
	// A small rounding allowance keeps the last line on the same sheet.
	err = b.call("browsingContext.print", object{
		"context": sheet.Context, "background": true, "shrinkToFit": false,
		"margin": object{"top": 0, "left": 0, "right": 0, "bottom": 0},
		"page":   object{"width": float64(s.W+1) * 2.54 / 96, "height": float64(s.H+1) * 2.54 / 96},
	}, &doc)
	if err != nil || !strings.HasPrefix(doc.Data, "JVBERi0") {
		return update{}, fail
	}
	// Name the app in our own sheet metadata. Limit the edit to Skia's
	// fixed Info dictionary, preserving object offsets and content streams.
	raw, err := base64.StdEncoding.DecodeString(doc.Data)
	if err != nil || !validPDF(raw) {
		return update{}, fail
	}
	head, _, _ := bytes.Cut(raw, []byte("endobj"))
	if bytes.Contains(head, []byte("/Title (Pallida)")) {
		const prefix = "/Creator ("
		if at := bytes.Index(head, []byte(prefix)); at >= 0 {
			value := head[at+len(prefix):]
			if bytes.IndexByte(value, ')') == len("Pallida") {
				copy(value, "Pallida")
				doc.Data = base64.StdEncoding.EncodeToString(raw)
			}
		}
	}
	return update{Status: "pdf", Title: title, PDF: doc.Data}, nil
}
