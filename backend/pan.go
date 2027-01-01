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

// Wheel events don't position the mouse. Some panels reveal their
// scrollbar only on hover. Leave ordinary pages alone: a mouse move can
// open a preview over the target and cause it to consume the wheel event.
const scrollHover = `(x,y) => {
    let hit=document.elementFromPoint(x,y)
    for (let i=0;i<8 && hit?.shadowRoot;i++) {
        const child=hit.shadowRoot.elementFromPoint(x,y)
        if (!child || child===hit) break
        hit=child
    }
    let hidden=false
    for (let el=hit;el;el=el.assignedSlot || el.parentElement || el.getRootNode().host) {
        if (!el.clientHeight || el.scrollHeight<=el.clientHeight) continue
        const overflow=getComputedStyle(el).overflowY
        if (overflow==="auto" || overflow==="scroll" ||
            (el===document.scrollingElement && overflow==="visible")) return false
        if (overflow==="hidden" && !el.matches(":hover")) hidden=true
    }
    return hidden
}`

func (b *browser) scroll(x, y, delta int) error {
	if delta == 0 {
		return nil
	}
	var probe struct{ Result struct{ Value bool } }
	err := b.call("script.callFunction", object{
		"functionDeclaration": scrollHover,
		"target":              object{"context": b.tab, "sandbox": "pallida"},
		"arguments":           []object{{"type": "number", "value": x}, {"type": "number", "value": y}},
		"awaitPromise":        false,
	}, &probe)
	if err != nil {
		return err
	}
	if probe.Result.Value {
		err = b.actions(object{"type": "pointer", "id": "pen", "parameters": object{"pointerType": "mouse"},
			"actions": []object{{"type": "pointerMove", "x": x, "y": y, "duration": 0}}})
		if err != nil {
			return err
		}
	}
	return b.actions(object{"type": "wheel", "id": "touch", "actions": []object{
		{"type": "scroll", "x": x, "y": y, "deltaX": 0, "deltaY": delta, "duration": 0}}})
}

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
