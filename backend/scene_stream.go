// SPDX-License-Identifier: MPL-2.0
package main

import (
	"encoding/base64"
	"fmt"
	"hash/maphash"
	"net/url"
	"os"
	"path/filepath"
	"strconv"
	"time"
)

// Only the engine pipe carries these packets. The manifest follows the
// last packet. Qt never sees in-progress pages or engine-supplied paths.
type layerPacket struct {
	ID    uint64
	First bool
	Data  string
}

type imageStream struct {
	send                  func(layerPacket) error
	nextID                uint64
	revision              string
	last                  *pageScene // only the delivered drawing plan, no image bytes
	first, reusing, force bool
}

func (b *browser) sameRevision(revision string) bool {
	var reply struct{ Result struct{ Value string } }
	err := b.call("script.evaluate", object{
		"expression": "globalThis.pallidaRevision?.()",
		"target":     object{"context": b.tab, "sandbox": "pallida"}, "awaitPromise": false,
	}, &reply)
	return err == nil && reply.Result.Value == revision
}

func (stream *imageStream) prepare(b *browser, msg *update, s *pageScene, layout uint64) {
	stream.first, stream.reusing = true, false
	if stream.revision == "" || msg.Loading || msg.Editing {
		return
	}
	// Keep addresses inside the engine. Bind reuse to the active document,
	// layout, image revision, scroll position, zoom, scale and JPEG quality.
	var key maphash.Hash
	key.SetSeed(sceneSeed)
	fmt.Fprintf(&key, "%q %q %q %q %x %d %g %d", msg.Active, msg.Document, b.lastURL, stream.revision, layout, b.zoom, b.rasterScale, b.frameQuality())
	s.View = strconv.FormatUint(key.Sum64(), 16)
	prior := stream.last
	if prior == nil || prior.View != s.View {
		return
	}
	// Only skip an entire automatic redraw for a stable single-image reader.
	// An explicit paint can recover even from a Qt decode failure.
	if !prior.hasGaps() && (!msg.Reader || stream.force) {
		return
	}
	stream.reusing = true
	s.Parts = append([]drawItem(nil), prior.Parts...)
	for i, p := range s.Parts {
		if p.Kind == "missing" && (p.Reason == "memory" || p.Reason == "capture") {
			s.Parts[i].Kind, s.Parts[i].Reason = "image", ""
		}
	}
}

func (s *pageScene) hasGaps() bool {
	if s == nil || s.Partial == "" {
		return false
	}
	for _, p := range s.Parts {
		if p.Kind == "missing" && (p.Reason == "memory" || p.Reason == "capture") {
			return true
		}
	}
	return false
}

// One short retry and two backoffs, including a last opportunity after
// the collection cooldown. A permanent failure must not poll forever.
type imageRetries struct{ attempts int }

func (r *imageRetries) schedule(s *pageScene) <-chan time.Time {
	delays := [...]time.Duration{1200 * time.Millisecond, 4 * time.Second, 6 * time.Second}
	if r.attempts >= len(delays) {
		return nil
	}
	for _, p := range s.Parts {
		if p.Kind == "missing" && p.Reason == "memory" {
			r.attempts++
			return time.After(delays[r.attempts-1])
		}
	}
	return nil
}

// Persistent charge includes the file and two decoded surfaces. The
// transient copies of the Base64 string are charged for one transfer at a time.
func storedCost(pixels, encoded int64) int64 {
	return imageCost(pixels, 0) + int64(base64.StdEncoding.DecodedLen(int(encoded)))
}

func (stream *imageStream) put(p *drawItem, data string, cost int64) error {
	stream.nextID++
	if err := stream.send(layerPacket{ID: stream.nextID, First: stream.first, Data: data}); err != nil {
		return err
	}
	stream.first = false
	p.Tile, p.resident = stream.nextID, cost
	return nil
}

// The relay stages one bounded generation in the private session directory.
// Keep file names unchanged when filling gaps so Qt reuses decoded images.
type storedLayer struct {
	name string
	cost int64
}
type layerStore struct {
	dir      string
	pending  map[uint64]storedLayer
	spent    int64
	previous [3]map[uint64]storedLayer
	view     string
	complete bool
	serial   uint64
}

func (l *layerStore) discard() {
	for _, file := range l.pending {
		os.Remove(file.name)
	}
	l.pending = nil
	l.spent = 0
}

func (l *layerStore) stage(packet layerPacket) {
	if packet.First {
		l.discard()
		l.pending = make(map[uint64]storedLayer)
	}
	if l.pending == nil || packet.ID == 0 || len(l.pending) >= maxSceneParts || len(packet.Data) > 8<<20 {
		return
	}
	if _, exists := l.pending[packet.ID]; exists {
		return
	}
	pixels := imagePixels(packet.Data)
	cost := storedCost(pixels, int64(len(packet.Data)))
	if pixels <= 0 || pixels > 4100000 || imageCost(pixels, int64(len(packet.Data))) > maxSceneMemory-l.spent {
		return
	}
	l.serial++
	name := filepath.Join(l.dir, fmt.Sprintf("tile-%d.jpg", l.serial))
	// The JPEG dimensions and memory budget were checked above. Decode
	// the complete payload before exposing any part of it to Qt.
	raw, err := base64.StdEncoding.DecodeString(packet.Data)
	if err != nil {
		return
	}
	if os.WriteFile(name, raw, 0600) != nil {
		os.Remove(name)
		return
	}
	l.pending[packet.ID] = storedLayer{name, cost}
	l.spent += cost
}

func (l *layerStore) present(msg *update) error {
	s := msg.Scene
	if msg.Status != "page" || msg.Private || msg.Frame != "" || !s.valid() || len(s.View) > 16 {
		return browserError("invalid scene")
	}
	next := make(map[uint64]storedLayer)
	var spent int64
	for i := range s.Parts {
		p := &s.Parts[i]
		if p.Kind != "image" {
			continue
		}
		id := p.Tile
		file, found := l.pending[id]
		if !found && s.View != "" && s.View == l.view {
			file, found = l.previous[0][id]
		}
		if !found || p.JPEG != "" || file.cost > maxSceneMemory-spent {
			p.skip("capture")
			s.Partial = "capture"
			continue
		}
		spent += file.cost
		next[id] = file
		p.Tile = 0
		p.Source = (&url.URL{Scheme: "file", Path: file.name}).String()
	}
	// The engine cannot see a failed host write. Keep the current good
	// frame in that case too, but only for this exact, verified view.
	if l.complete && s.View != "" && s.View == l.view && s.Partial != "" {
		msg.Scene, msg.Sample = nil, nil
		return nil
	}
	for id := range next {
		delete(l.pending, id)
	}
	l.advance(next, s.View)
	l.complete = s.Partial == ""
	s.View = ""
	return nil
}

func (l *layerStore) advance(next map[uint64]storedLayer, view string) {
	// Match the existing three-generation lifetime, retaining a reused
	// tile until it leaves the last generation still referencing it.
	for id, file := range l.previous[2] {
		if next[id] != file && l.previous[0][id] != file && l.previous[1][id] != file {
			os.Remove(file.name)
		}
	}
	l.previous = [3]map[uint64]storedLayer{next, l.previous[0], l.previous[1]}
	l.view = view
	l.complete = false
}
