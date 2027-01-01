// SPDX-License-Identifier: MPL-2.0
package main

import (
	_ "embed"
	"encoding/json"
)

// Distances are fractions of the visible viewport. No page content
// crosses into QML during a drag.
type panBounds struct {
	Left  float64 `json:"left"`
	Right float64 `json:"right"`
	Root  bool    `json:"root"`
}

//go:embed pan.js
var panScript string

func (b *browser) pan(x, y, dx float64) (*panBounds, error) {
	number := func(n float64) object { return object{"type": "number", "value": n} }
	var reply struct{ Result struct{ Value string } }
	err := b.call("script.callFunction", object{"functionDeclaration": panScript,
		"target":       object{"context": b.tab, "sandbox": "pallida"},
		"arguments":    []object{number(x), number(y), number(max(-1, min(1, dx)))},
		"awaitPromise": false}, &reply)
	if err != nil {
		return nil, err
	}
	var bounds *panBounds
	if json.Unmarshal([]byte(reply.Result.Value), &bounds) != nil {
		return nil, browserError("library changed")
	}
	return bounds, nil
}
