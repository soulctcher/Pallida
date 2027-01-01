// SPDX-License-Identifier: MPL-2.0

package main

import (
	"os"
	"runtime"
	"strconv"
	"strings"
	"time"
)

const browserUnit = "pallida-browser"

type memoryGuard struct {
	lastTrim time.Time
}

// Leave space for the transient bitmap, compositor surfaces and JPEG copies
// of a high-resolution frame. Repeated collection on every page is expensive.
func (g *memoryGuard) due(now time.Time, current []byte) bool {
	used, err := strconv.ParseUint(strings.TrimSpace(string(current)), 10, 64)
	if err != nil || used < 690<<20 || now.Sub(g.lastTrim) < 10*time.Second {
		return false
	}
	g.lastTrim = now
	return true
}

func (b *browser) trimBeforeCapture() {
	if runtime.GOARCH != "arm64" || b.native == nil {
		return
	}
	// The service accounts for the controller and all browser processes.
	// Older kernels without the counter can still capture the page.
	current, err := os.ReadFile("/sys/fs/cgroup/system.slice/" + browserUnit + ".service/memory.current")
	if err == nil && b.memory.due(time.Now(), current) {
		_, _ = b.native.call(b.ctx, command{Op: "trimMemory"})
	}
}
