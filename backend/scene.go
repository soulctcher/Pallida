// SPDX-License-Identifier: MPL-2.0

package main

import (
	"bytes"
	_ "embed"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"hash/maphash"
	"image/jpeg"
	"net/url"
	"os"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"time"
)

//go:embed scene.js
var layoutFunction string

//go:embed scene_revision.js
var revisionFunction string

// Bound the size of the QML object tree. Image allocation has a separate
// budget based on live memory and decoded pixels, independent of count.
const maxSceneParts = 260

// Only these fixed data types cross the AppLoad boundary. No HTML, QML,
// script, remote URL or filename from a page is ever evaluated by Qt.
type drawItem struct {
	Kind      string  `json:"kind"`
	Reason    string  `json:"reason,omitempty"`
	X         float64 `json:"x"`
	Y         float64 `json:"y"`
	W         float64 `json:"w"`
	H         float64 `json:"h"`
	C         string  `json:"c,omitempty"`
	Radius    float64 `json:"radius,omitempty"`
	Stroke    string  `json:"stroke,omitempty"`
	Thickness float64 `json:"thickness,omitempty"`
	Text      string  `json:"text,omitempty"`
	Size      float64 `json:"size,omitempty"`
	Weight    int     `json:"weight,omitempty"`
	Family    string  `json:"family,omitempty"`
	Generic   string  `json:"generic,omitempty"`
	Italic    bool    `json:"italic,omitempty"`
	Underline bool    `json:"underline,omitempty"`
	JPEG      string  `json:"jpeg,omitempty"`
	Source    string  `json:"source,omitempty"`
	Tile      uint64  `json:"tile,omitempty"`
	digest    string
	resident  int64
}
type pageScene struct {
	Partial           string     `json:"partial,omitempty"`
	SimplifiedEffects bool       `json:"simplifiedEffects,omitempty"`
	W                 int        `json:"w"`
	H                 int        `json:"h"`
	Paper             string     `json:"paper"`
	Parts             []drawItem `json:"parts"`
	Key               string     `json:"key"`
	View              string     `json:"view,omitempty"`
	transferred       int
}
type renderSample struct {
	Mode    string `json:"mode"`
	Reason  string `json:"reason,omitempty"`
	Capture int64  `json:"capture"`
	Bytes   int    `json:"bytes"`
	KiB     int64  `json:"kib,omitempty"`
}

var sceneColor = regexp.MustCompile("^#[0-9a-f]{6}$").MatchString
var sceneFont = regexp.MustCompile("^[a-zA-Z0-9 -]{0,52}$").MatchString
var sceneSeed = maphash.MakeSeed()

func rendererMode(name string) string {
	if name == "native" {
		return name
	}
	return ""
}

// Never send a private page's text to the layout layer. Local documents
// also need the browser's own viewer, regardless of the web page setting.
func (u *update) imageOnly() bool {
	return u.Private || u.Site == "Local download"
}

func (s *pageScene) valid() bool {
	if s.W < 1 || s.H < 1 || s.W > 8192 || s.H > 8192 || !sceneColor(s.Paper) || len(s.Parts) > maxSceneParts {
		return false
	}
	images, text := 0, 0
	for _, p := range s.Parts {
		if p.Source != "" || p.Tile != 0 && (p.Kind != "image" || p.JPEG != "") || p.W <= 0 || p.H <= 0 || max(p.W, p.H) > 65536 || p.X < -65536 || p.Y < -65536 || p.X > float64(s.W) || p.Y > float64(s.H) {
			return false
		}
		switch p.Kind {
		case "text":
			text += len(p.Text)
			if !sceneColor(p.C) || p.Size <= 0 || p.Size > 256 || p.Weight < 1 || p.Weight > 1000 || !sceneFont(p.Family) || (p.Generic != "sans" && p.Generic != "mono" && p.Generic != "serif") || p.JPEG != "" {
				return false
			}
		case "rect":
			fill := sceneColor(p.C) || p.C == "" && p.Stroke != ""
			border := p.Stroke == "" && p.Thickness == 0 || sceneColor(p.Stroke) && p.Thickness > 0 && p.Thickness <= 256
			if !fill || !border || p.Radius < 0 || p.Radius > 65536 || p.JPEG != "" {
				return false
			}
		case "missing":
			if s.Partial == "" || p.JPEG != "" || (p.Reason != "memory" && p.Reason != "capture" && p.Reason != "load" && p.Reason != "layout") {
				return false
			}
			fallthrough
		case "image":
			images++
			if p.X < 0 || p.Y < 0 || p.X+p.W > float64(s.W) || p.Y+p.H > float64(s.H) {
				return false
			}
		default:
			return false
		}
	}
	return (text > 0 || images > 0) && text <= 32768
}

func (s *pageScene) printable() bool {
	if s == nil || s.Partial != "" {
		return false
	}
	hasText := false
	for _, p := range s.Parts {
		if p.Kind == "missing" {
			return false
		}
		if p.Kind == "text" && p.Text != "" {
			hasText = true
		}
	}
	return hasText
}

func (b *browser) sceneAllowed(msg *update) bool {
	return b.renderer != "" && !msg.Private && msg.Document != "" && msg.Active == b.tab &&
		(b.renderer == "native" || !msg.Editing && !msg.Reader && !msg.Loading) &&
		(strings.HasPrefix(msg.Address, "https://") || strings.HasPrefix(msg.Address, "http://"))
}

// The isolated sandbox and its change counter follow the document.
func (b *browser) layoutProbe(msg *update) string {
	if !b.sceneAllowed(msg) {
		return ""
	}
	install := ""
	if b.sceneDocument != msg.Document {
		install = "globalThis.pallidaLayout=" + layoutFunction + "\n"
	}
	forced := strconv.FormatBool(b.renderer == "native")
	revision := ""
	if b.renderer == "native" && b.tiles.send != nil {
		if install != "" {
			install += "globalThis.pallidaRevision ??= " + revisionFunction + "\n"
		}
		revision = "result.revision=globalThis.pallidaRevision?.()"
	}
	return `if (` + forced + ` || !editing && !reader) {
            const start=performance.now()
            ` + install + `
            result.scene=globalThis.pallidaLayout?.(` + forced + `)
            ` + revision + `
            result.layoutMS=Math.round(performance.now()-start)
        }`
}

// Capture only visible raster regions. This uses the existing browser's
// authenticated pixels, with no second HTTP request from the tablet UI.
func (b *browser) scene(msg *update, raw string) (*pageScene, string) {
	return b.buildScene(msg, raw, nil)
}

func (b *browser) buildScene(msg *update, raw string, stream *imageStream) (*pageScene, string) {
	if !b.sceneAllowed(msg) {
		if msg.Private {
			return nil, "private"
		}
		return nil, "page"
	}
	if raw == "" {
		var reply struct{ Result struct{ Value string } }
		extract := strings.TrimSpace(layoutFunction) + "(" + strconv.FormatBool(b.renderer == "native") + ")"
		if err := b.call("script.evaluate", object{"expression": extract, "target": object{"context": b.tab, "sandbox": "pallida"}, "awaitPromise": false}, &reply); err != nil {
			return nil, "page"
		}
		raw = reply.Result.Value
		b.sceneDocument = ""
	} else {
		b.sceneDocument = msg.Document
	}
	switch raw {
	case "complex", "effects", "interactive", "images", "clipping", "overlap", "typography", "noText", "pending", "page":
		return nil, raw
	}
	var s pageScene
	if len(raw) > 60<<10 || json.Unmarshal([]byte(raw), &s) != nil || !s.valid() {
		return nil, "complex"
	}
	for _, p := range s.Parts {
		if p.Tile != 0 || p.JPEG != "" {
			return nil, "complex"
		}
	}
	s.View = ""
	var key maphash.Hash
	key.SetSeed(sceneSeed)
	key.WriteString(msg.Document)
	key.WriteString(raw)
	if b.renderer == "native" {
		if stream != nil {
			stream.prepare(b, msg, &s, key.Sum64())
		}
		b.nativeImages(&s, &key, stream)
	} else {
		total := 0
		for i := range s.Parts {
			p := &s.Parts[i]
			if p.Kind != "image" {
				continue
			}
			data, err := b.regionJPEG(*p)
			total += len(data)
			if err != nil || data == "" || total > 5<<20 {
				return nil, "images"
			}
			p.JPEG = data
			key.WriteString(strconv.FormatUint(maphash.String(sceneSeed, data), 16))
			key.WriteByte(0)
		}
	}
	s.Key = strconv.FormatUint(key.Sum64(), 16)
	if stream != nil && s.View != "" {
		if !b.sameRevision(stream.revision) {
			// Never splice old tiles into an image that changed mid-capture.
			if stream.reusing || msg.Reader {
				return nil, "changed"
			}
			s.View = ""
		} else if prior := stream.last; prior != nil && s.View == prior.View && prior.Partial == "" && s.Partial != "" {
			kept := *prior
			kept.transferred = s.transferred
			return &kept, ""
		}
	}
	return &s, s.Partial
}

// Measure the independent paths before Qt. Compare includes BOTH captures
// and is only useful for alignment. Never keep content or a URL in logs.
func (u *update) measureFrame(mode, reason string) {
	size := base64.StdEncoding.DecodedLen(len(u.Frame))
	if u.Scene != nil {
		size += u.Scene.transferred
		// Don't copy every base64 payload just to measure the frame.
		meta := *u.Scene
		meta.Parts = append([]drawItem(nil), meta.Parts...)
		for i, p := range meta.Parts {
			if p.JPEG != "" {
				size += base64.StdEncoding.DecodedLen(len(p.JPEG)) + len(`,"jpeg":""`)
				meta.Parts[i].JPEG = ""
			}
		}
		data, _ := json.Marshal(meta)
		size += len(data)
	} else if mode != "native" {
		mode = "standard"
	}
	sample := &renderSample{Mode: mode, Reason: reason, Capture: u.captureMS, Bytes: size}
	if memory, err := os.ReadFile("/sys/fs/cgroup/system.slice/" + browserUnit + ".service/memory.current"); err == nil {
		n, _ := strconv.ParseInt(strings.TrimSpace(string(memory)), 10, 64)
		sample.KiB = n / 1024
	}
	u.Sample = sample
}

func (u *update) fingerprint(seed maphash.Seed) uint64 {
	if u.SceneIssue != "" {
		return maphash.String(seed, u.Document+"\x00"+u.SceneIssue)
	}
	if u.Scene == nil {
		return maphash.String(seed, u.Frame)
	}
	var h maphash.Hash
	h.SetSeed(seed)
	h.WriteString(u.Scene.Key)
	h.WriteString(u.Scene.View)
	h.WriteString(u.Frame)
	return h.Sum64()
}

func scenePath(dir string, seq, slot int) string {
	return filepath.Join(dir, fmt.Sprintf("%d-%d.jpg", seq, slot))
}
func removeScene(dir string, seq, slots int) {
	for i := 0; i < slots; i++ {
		os.Remove(scenePath(dir, seq, i))
	}
}
func sceneFiles(dir string, seq int, msg *update) error {
	if msg.Private || msg.Status != "page" || !msg.Scene.valid() {
		return browserError("invalid scene")
	}
	slot := 0
	var spent int64
	for i := range msg.Scene.Parts {
		p := &msg.Scene.Parts[i]
		if p.Kind != "image" {
			continue
		}
		// Validate the total again on the host before handing files to
		// the tablet shell. The shell is outside the browser's cgroup.
		if msg.Frame == "" {
			cost := imageCost(imagePixels(p.JPEG), int64(len(p.JPEG)))
			if cost > maxSceneMemory-spent {
				p.skip("memory")
				msg.Scene.Partial = "memory"
				continue
			}
			spent += cost
		}
		name := scenePath(dir, seq, slot)
		if err := writeLayer(name, p.JPEG); err != nil {
			if msg.Frame == "" {
				p.skip("capture")
				msg.Scene.Partial = "capture"
				continue
			}
			return err
		}
		p.JPEG = ""
		p.Source = (&url.URL{Scheme: "file", Path: name}).String()
		slot++
	}
	return nil
}

func writeLayer(name, data string) error {
	if len(data) > 8<<20 {
		return browserError("invalid image")
	}
	raw, err := base64.StdEncoding.DecodeString(data)
	if err != nil {
		return err
	}
	cfg, err := jpeg.DecodeConfig(bytes.NewReader(raw))
	if err != nil || cfg.Width*cfg.Height > 4100000 {
		return browserError("invalid image")
	}
	if err = os.WriteFile(name, raw, 0600); err != nil {
		os.Remove(name)
	}
	return err
}

func (b *browser) captureOutput(msg *update, layout string, layoutMS int64) error {
	quality := b.frameQuality()
	start := time.Now()
	var reason string
	mode := b.renderer
	if msg.imageOnly() {
		mode = ""
	}
	if mode == "native" && b.tiles.send != nil {
		msg.Scene, reason = b.buildScene(msg, layout, &b.tiles)
		if reason == "changed" {
			return browserError("library changed")
		}
	} else if mode != "" {
		msg.Scene, reason = b.scene(msg, layout)
	}
	// A missing web layout offers an explicit switch to Compatibility.
	if mode == "native" && msg.Scene == nil {
		msg.SceneIssue = reason
		msg.Timing = nil
	}
	if mode != "native" {
		var shot struct{ Data string }
		err := b.call("browsingContext.captureScreenshot", object{"context": b.tab, "origin": "viewport", "format": object{"type": "image/jpeg", "quality": float64(quality) / 100}}, &shot)
		if err != nil {
			return err
		}
		msg.Frame = shot.Data
	}
	msg.captureMS = time.Since(start).Milliseconds() + layoutMS
	if b.measureSince != 0 && !msg.Private {
		msg.measureFrame(mode, reason)
	}
	return nil
}
