// SPDX-License-Identifier: MPL-2.0

package main

import (
	"encoding/json"
	"errors"
	"os"
	"path/filepath"
)

// Chrome and Qt use the same device clock. Absolute times and sequence IDs
// travel only with the live frame. Never put them in the on-disk log.
type pageTiming struct {
	Serial       int   `json:"serial"`
	Started      int64 `json:"started"`
	Loaded       int64 `json:"loaded"`
	Drawn        int64 `json:"drawn,omitempty"`
	Since        int64 `json:"since,omitempty"`
	Capture      int64 `json:"capture"`
	JPEGQuality  int   `json:"jpegQuality,omitempty"`
	Route        bool  `json:"route"`
	LoadFallback bool  `json:"loadFallback,omitempty"`
}

// Keep a small comparison history only when the owner enables Developer
// Options. A record contains no page, user, profile or tab identifiers.
type timingRecord struct {
	Version      string `json:"version"`
	Load         int64  `json:"load"`
	Render       *int64 `json:"render"`
	Total        int64  `json:"total"`
	Capture      int64  `json:"capture"`
	JPEGQuality  int    `json:"jpegQuality,omitempty"`
	LoadFallback bool   `json:"loadFallback,omitempty"`
	Full         bool   `json:"full"`
	Route        bool   `json:"route"`
	ReadyOnly    bool   `json:"readyOnly"`
}

const maxTimings = 40

type timingLog struct {
	dir   string
	frame *pageTiming
	last  int
}

func (l *timingLog) file() string { return filepath.Join(l.dir, "timings.json") }

func (l *timingLog) read() []timingRecord {
	data, err := os.ReadFile(l.file())
	var rows []timingRecord
	if err != nil || len(data) > 16384 || json.Unmarshal(data, &rows) != nil || len(rows) > maxTimings {
		return nil
	}
	// The preview called the end-to-end measurement Render. Those records
	// have neither a first paint timestamp nor resource response timings.
	for i, row := range rows {
		if row.Total == 0 && row.Render != nil && *row.Render > 0 {
			rows[i].Total, rows[i].Render, rows[i].LoadFallback = *row.Render, nil, true
		}
	}
	return rows
}

func (l *timingLog) clear() error {
	l.frame = nil
	err := os.Remove(l.file())
	if errors.Is(err, os.ErrNotExist) {
		return nil
	}
	return err
}

func (l *timingLog) observe(u update) {
	if u.Status == "page" {
		if u.Private || u.Loading || u.Timing == nil || u.Timing.Serial <= l.last {
			l.frame = nil
		} else if u.Frame != "" || l.frame == nil || l.frame.Serial != u.Timing.Serial || l.frame.Loaded != u.Timing.Loaded || l.frame.Drawn != u.Timing.Drawn {
			l.frame = u.Timing
		}
	}
}

// Accept a single Qt presentation acknowledgement for this completed page.
// Stale replies after another navigation or a private tab switch are ignored.
func (l *timingLog) record(cmd command) error {
	t := l.frame
	if t == nil || t.Serial != cmd.Serial || (cmd.Value != "presented" && cmd.Value != "ready") {
		return nil
	}
	load := t.Loaded - t.Started
	total := int64(cmd.Delta)
	// A nonvisual dependency can finish after the last visible change.
	if load < 0 || load > 3600000 || total < 0 || total > 3600000 || t.Capture < 0 {
		return nil
	}
	l.last = t.Serial
	l.frame = nil
	r := timingRecord{Version: appVersion, Load: load, Total: total, Capture: t.Capture, JPEGQuality: t.JPEGQuality,
		Route: t.Route, Full: cmd.Full, ReadyOnly: cmd.Value == "ready", LoadFallback: t.LoadFallback}
	if t.Drawn > 0 && t.Drawn <= t.Started+total {
		elapsed := t.Started + total - t.Drawn
		r.Render = &elapsed
	}
	rows := append([]timingRecord{r}, l.read()...)
	data, err := json.Marshal(rows[:min(len(rows), maxTimings)])
	if err != nil {
		return err
	}
	return atomicFile(l.file(), data)
}
