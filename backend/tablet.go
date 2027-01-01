// SPDX-License-Identifier: MPL-2.0

package main

import (
	"encoding/binary"
	"io"
	"os"
	"strings"
	"syscall"
)

// QMLDiff identifiers for the small part of the native document service we
// need. Resolve them on the tablet, outside the browser's filesystem.
const (
	tabletTable         = "/home/root/xovi/exthome/qt-resource-rebuilder/hashtab"
	tableVersion uint64 = 17607111715072197239
)

type tabletAPI struct {
	Module     string `json:"module"`
	Store      string `json:"store"`
	Ready      string `json:"ready"`
	Controller string `json:"controller,omitempty"`
	Create     string `json:"create,omitempty"`
	Importer   string `json:"importer"`
	Submit     string `json:"submit"`
}

func tabletBindings(table, release string) *tabletAPI {
	info, err := os.ReadFile(release)
	if err != nil {
		return nil
	}
	var version string
	for _, line := range strings.Split(string(info), "\n") {
		if value, ok := strings.CutPrefix(line, "IMG_VERSION="); ok {
			version = strings.Trim(value, "\"'")
			break
		}
	}
	f, err := os.OpenFile(table, os.O_RDONLY|syscall.O_NOFOLLOW|syscall.O_NONBLOCK, 0)
	if err != nil {
		return nil
	}
	defer f.Close()
	st, err := f.Stat()
	if err != nil || !st.Mode().IsRegular() || st.Size() > 8<<20 {
		return nil
	}
	data := make([]byte, st.Size())
	if _, err := io.ReadFull(f, data); err != nil {
		return nil
	}
	return resolveTabletAPI(data, version)
}

// QMLDiff stores big-endian (u64 key, u32 byte length, UTF-8 value)
// records. Ignore unrelated strings. Only fixed, individually checked
// identifiers may be used in the QML module declaration.
func resolveTabletAPI(data []byte, version string) *tabletAPI {
	var api tabletAPI
	var a, b, c string
	wanted := map[uint64]*string{
		6504469795: &a, 6504031891: &b, 233735394140446: &c,
		233694067165438: &api.Store, 233731891648090: &api.Ready,
		2918312801265623842: &api.Controller, 1343967321191992457: &api.Create,
		5624024672863542138: &api.Importer, 2127870532406718110: &api.Submit,
	}
	for len(data) != 0 {
		if len(data) < 12 {
			return nil
		}
		key := binary.BigEndian.Uint64(data)
		size := binary.BigEndian.Uint32(data[8:])
		data = data[12:]
		if uint64(size) > uint64(len(data)) {
			return nil
		}
		value := data[:size]
		data = data[size:]
		if key == tableVersion && (version == "" || string(value) != version) {
			return nil
		}
		if dest := wanted[key]; dest != nil {
			if *dest != "" || !tabletIdentifier(value, key) {
				return nil
			}
			*dest = string(value)
		}
	}
	// The optional folder controller moved between releases. Existing
	// destinations do not require either folder creation identifier.
	if a == "" || b == "" || c == "" || api.Store == "" || api.Ready == "" || api.Importer == "" || api.Submit == "" {
		return nil
	}
	api.Module = a + "." + b + "." + c
	return &api
}

func tabletIdentifier(value []byte, key uint64) bool {
	if len(value) == 0 || len(value) > 64 {
		return false
	}
	// The QMLDiff hash for these identifiers uses ASCII and uint64 wraparound.
	hash := uint64(5481)
	for _, ch := range value {
		if !(ch >= 'a' && ch <= 'z' || ch >= 'A' && ch <= 'Z') {
			return false
		}
		hash = hash*33 + uint64(ch)
	}
	return hash == key
}
