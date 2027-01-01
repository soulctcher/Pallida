// SPDX-License-Identifier: MPL-2.0
package main

import (
	"encoding/base64"
	"hash/maphash"
	"image/jpeg"
	"math"
	"strconv"
	"strings"
)

// Account for the decoded Qt image, a copy during replacement, the
// encoded data in transit and the per-item cost of the QML scene.
func imageCost(pixels, encoded int64) int64 {
	return (32 << 10) + 8*pixels + 8*encoded
}

func imagePixels(data string) int64 {
	r := base64.NewDecoder(base64.StdEncoding, strings.NewReader(data))
	cfg, err := jpeg.DecodeConfig(r)
	if err != nil || cfg.Width <= 0 || cfg.Height <= 0 {
		return 0
	}
	return int64(cfg.Width) * int64(cfg.Height)
}

func (b *browser) regionJPEG(p drawItem) (string, error) {
	var shot struct{ Data string }
	err := b.call("browsingContext.captureScreenshot", object{
		"context": b.tab, "origin": "viewport",
		"clip":   object{"type": "box", "x": p.X, "y": p.Y, "width": p.W, "height": p.H},
		"format": object{"type": "image/jpeg", "quality": float64(b.frameQuality()) / 100},
	}, &shot)
	return shot.Data, err
}

// Split on a CSS pixel boundary so adjacent tiles retain the original
// viewport coordinates even when page zoom changes the capture density.
func bisectRegion(p drawItem) (drawItem, drawItem) {
	a, b := p, p
	if p.W > p.H {
		a.W = math.Floor(p.W / 2)
		b.X += a.W
		b.W -= a.W
	} else {
		a.H = math.Floor(p.H / 2)
		b.Y += a.H
		b.H -= a.H
	}
	return a, b
}

func (p *drawItem) skip(reason string) {
	*p = drawItem{Kind: "missing", X: p.X, Y: p.Y, W: p.W, H: p.H, Reason: reason}
}

// Native-only path. Reserve a slot for every remaining drawing command.
// A failed tile can never evict a later text run or force a viewport shot.
func (b *browser) nativeImages(s *pageScene, key *maphash.Hash, stream *imageStream) {
	original := s.Parts
	s.Parts = make([]drawItem, 0, len(original))
	spare := maxSceneParts - len(original)
	scale := b.rasterScale
	if scale <= 0 {
		scale = 1
	}
	var spent, retained int64
	if stream != nil {
		for _, p := range original {
			retained += p.resident
		}
		b.trimForImages(original, scale)
	}
	// Reused files and surfaces are already reflected in live memory. They
	// still count against the hard limit on the whole displayed scene.
	remaining := func() int64 {
		return min(maxSceneMemory-retained, b.memory.imageRoom()) - spent
	}
	var deferred string
	var capture func(drawItem, bool)
	capture = func(p drawItem, retry bool) {
		if deferred != "" {
			p.skip(deferred)
			key.WriteString(deferred)
			s.Parts = append(s.Parts, p)
			return
		}
		room := remaining()
		pixels := int64(math.Ceil(p.W*scale) * math.Ceil(p.H*scale))
		// Leave room for a noisy, high-quality JPEG and the browser's
		// transient surface. Recheck the actual allocation after the call.
		tilePixels := min(int64(1<<20), (room-(32<<10))/40)
		split := func(again bool) {
			spare--
			a, b := bisectRegion(p)
			capture(a, again)
			capture(b, again)
		}
		reason := "memory"
		if pixels > tilePixels {
			if room < imageCost(1, 0) {
				deferred = "memory"
			}
			if spare > 0 && tilePixels >= 64<<10 && max(p.W, p.H) >= 2 {
				split(retry)
				return
			}
		} else {
			data, err := b.regionJPEG(p)
			size := imagePixels(data)
			if err != nil || size == 0 {
				// One smaller retry can salvage a large failed clip. Do
				// not pile up requests behind a timed-out browser.
				if err == errDelayed || b.expired != 0 {
					deferred = "capture"
				} else if retry && spare > 0 && pixels > 256<<10 && max(p.W, p.H) >= 2 {
					split(false)
					return
				}
				reason = "capture"
			} else {
				peak := imageCost(size, int64(len(data)))
				if size <= 4100000 && peak <= room && peak <= remaining() {
					p.digest = strconv.FormatUint(maphash.String(sceneSeed, data), 16)
					if stream == nil {
						spent += peak
						p.JPEG = data
					} else {
						cost := storedCost(size, int64(len(data)))
						if stream.put(&p, data, cost) != nil {
							reason, deferred = "capture", "capture"
						} else {
							spent += cost
							s.transferred += base64.StdEncoding.DecodedLen(len(data))
						}
					}
					if p.JPEG != "" || p.Tile != 0 {
						key.WriteString(p.digest)
						key.WriteByte(0)
						s.Parts = append(s.Parts, p)
						return
					}
				}
			}
		}
		p.skip(reason)
		key.WriteString(reason)
		s.Partial = reason
		s.Parts = append(s.Parts, p)
	}
	for _, p := range original {
		if p.Tile != 0 {
			key.WriteString(p.digest)
			key.WriteByte(0)
			s.Parts = append(s.Parts, p)
		} else if p.Kind == "image" {
			capture(p, true)
		} else {
			s.Parts = append(s.Parts, p)
		}
	}
}
