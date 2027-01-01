// SPDX-License-Identifier: MPL-2.0

package main

import (
	"os"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"time"
)

const browserUnit = "pallida-browser"
const maxSceneMemory = 96 << 20

type memoryGuard struct {
	lastTrim time.Time
	group    string
	readRoom func() int64
}

// The browser runs inside a service limit. Qt decodes the images in the
// tablet shell, outside that limit. Keep space in both for existing frames,
// navigation and compositor allocations while a new scene is assembled.
func sceneRoom(systemFree, serviceFree int64) int64 {
	allow := func(free, reserve int64) int64 {
		if free < 0 {
			return 48 << 20 // Counter absent on an older firmware.
		}
		return max(0, (free-reserve)/2)
	}
	return min(maxSceneMemory, allow(systemFree, 192<<20), allow(serviceFree, 96<<20))
}

func (g *memoryGuard) groupDir() string {
	if g.group == "" {
		g.group = "/sys/fs/cgroup/system.slice/" + browserUnit + ".service"
		data, _ := os.ReadFile("/proc/self/cgroup")
		for _, line := range strings.Split(string(data), "\n") {
			if name, ok := strings.CutPrefix(line, "0::/"); ok {
				path := filepath.Join("/sys/fs/cgroup", filepath.Clean("/"+name))
				if _, err := os.Stat(filepath.Join(path, "memory.current")); err == nil {
					g.group = path
				}
				break
			}
		}
	}
	return g.group
}

func memoryNumber(dir, name string) int64 {
	raw, err := os.ReadFile(filepath.Join(dir, name))
	if err == nil {
		if n, err := strconv.ParseInt(strings.TrimSpace(string(raw)), 10, 64); err == nil && n >= 0 {
			return n
		}
	}
	return -1
}

func (g *memoryGuard) imageRoom() int64 {
	if g.readRoom != nil {
		return g.readRoom()
	}
	system, service := int64(-1), int64(-1)
	info, _ := os.ReadFile("/proc/meminfo")
	for _, line := range strings.Split(string(info), "\n") {
		if value, ok := strings.CutPrefix(line, "MemAvailable:"); ok {
			if k, err := strconv.ParseInt(strings.TrimSpace(strings.TrimSuffix(value, "kB")), 10, 64); err == nil {
				system = k * 1024
			}
			break
		}
	}
	dir := g.groupDir()
	limit, used := memoryNumber(dir, "memory.max"), memoryNumber(dir, "memory.current")
	if limit > 0 && used >= 0 {
		service = max(0, limit-used)
	}
	return sceneRoom(system, service)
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
	current, err := os.ReadFile(filepath.Join(b.memory.groupDir(), "memory.current"))
	if err == nil && b.memory.due(time.Now(), current) {
		_, _ = b.native.call(b.ctx, command{Op: "trimMemory"})
	}
}
