// SPDX-License-Identifier: MPL-2.0

package main

import (
	"context"
	"encoding/json"
	"net"
	"os/exec"
	"runtime"
	"time"
)

// Only the engine pipe carries the full address. It never goes into the
// AppLoad response, command line, preferences or a session file.
type engineReply struct {
	update
	Resume string       `json:"resume,omitempty"`
	Layer  *layerPacket `json:"layer,omitempty"`
}

type session struct {
	home, resume, active string
	shown                bool
	launch               func(string) (*exec.Cmd, error)
	controls             chan command
	pen                  chan bool
}

func (s *session) observe(msg engineReply) {
	if msg.Status != "page" {
		return
	}
	s.shown = true
	if msg.Active != s.active || msg.Private || !msg.Loading {
		s.resume = ""
	}
	s.active = msg.Active
	if !msg.Private && !msg.Loading && msg.Security == "secure" && msg.Active != "" && validURL(msg.Resume) {
		s.resume = msg.Resume
	}
}

func (s *session) failure() update {
	msg := update{Fatal: true, Error: "Pallida could not start. Try again."}
	if s.resume != "" {
		msg.Error = "The browser stopped. Retry reopens the last page."
		msg.CanResume = true
	} else if s.shown {
		msg.Error = "The browser stopped. This page can’t be restored."
		msg.Status = "newTabOnly"
	}
	return msg
}

// Keep one reader and one pen monitor alive for the whole AppLoad session.
// Discard in-flight actions on failure. Only an explicit user choice can
// start a replacement engine, after the previous service has exited.
func serve(parent context.Context, c *net.UnixConn, home string, launch func(string) (*exec.Cmd, error)) {
	ctx, cancel := context.WithCancel(parent)
	defer cancel()
	s := session{home: home, launch: launch, controls: make(chan command, 8), pen: make(chan bool, 2)}
	if runtime.GOARCH == "arm64" {
		go proximity(ctx, s.pen)
	}
	defer func() { c.SetReadDeadline(time.Now()) }()
	go func() {
		defer close(s.controls)
		for {
			control, err := readPacket(c)
			if err != nil {
				return
			}
			select {
			case s.controls <- control:
			case <-ctx.Done():
				return
			}
		}
	}()
	failed := false
	for {
		select {
		case <-ctx.Done():
			return
		case near := <-s.pen:
			if sendPacket(c, update{Near: &near}) != nil {
				return
			}
		case first, ok := <-s.controls:
			if !ok {
				return
			}
			if (!failed && first.Op != "start") || (failed && first.Op != "retry" && first.Op != "restartBlank") {
				continue
			}
			first.Value = ""
			if first.Op == "restartBlank" || s.shown && s.resume == "" {
				first.Value = defaultHome
				s.resume = ""
			} else if failed {
				first.Value = s.resume
			}
			first.Op = "start"
			if s.relay(ctx, c, first) == nil {
				return
			}
			failed = true
			if ctx.Err() != nil || sendPacket(c, s.failure()) != nil {
				return
			}
		}
	}
}

func encodeCommand(control command) []byte {
	packet, _ := json.Marshal(control)
	return append(packet, '\n')
}
