// SPDX-License-Identifier: MPL-2.0

package main

import (
	"context"
	"os"
	"path/filepath"
	"strings"
	"syscall"
	"time"
	"unsafe"
)

// Ask only for BTN_TOOL_PEN / BTN_TOOL_RUBBER state on the built-in
// Marker. Never grab the device or read coordinates or touch events.
func markerNear(keys *[64]byte) bool {
	return keys[320/8]&3 != 0
}
func proximity(ctx context.Context, changes chan<- bool) {
	devices, _ := filepath.Glob("/sys/class/input/event*/device/name")
	for _, name := range devices {
		label, _ := os.ReadFile(name)
		if !strings.Contains(strings.ToLower(string(label)), "marker") {
			continue
		}
		device := filepath.Base(filepath.Dir(filepath.Dir(name)))
		f, err := os.OpenFile("/dev/input/"+device, os.O_RDONLY|syscall.O_NONBLOCK, 0)
		if err != nil {
			continue
		}
		defer f.Close()
		var keys [64]byte
		const evioCGKey = 0x80004518 | (len(keys) << 16)
		ticker := time.NewTicker(35 * time.Millisecond)
		defer ticker.Stop()
		initial, prev := true, false
		for {
			_, _, errno := syscall.Syscall(syscall.SYS_IOCTL, f.Fd(), uintptr(evioCGKey), uintptr(unsafe.Pointer(&keys[0])))
			if errno != 0 {
				return
			}
			near := markerNear(&keys)
			if initial || near != prev {
				select {
				case changes <- near:
				case <-ctx.Done():
					return
				}
				prev, initial = near, false
			}
			select {
			case <-ctx.Done():
				return
			case <-ticker.C:
			}
		}
	}
}
