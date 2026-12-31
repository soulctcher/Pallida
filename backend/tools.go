// SPDX-License-Identifier: MPL-2.0

package main

import (
	"encoding/base64"
	"os"
	"path/filepath"
	"strings"
)

func (b *browser) tools(cmd command) (update, error) {
	if cmd.Op == "print" {
		return b.printPage(cmd.Value)
	}
	r, err := b.native.call(b.ctx, cmd)
	if err != nil {
		return update{}, err
	}
	switch cmd.Op {
	case "openHistory", "openSuggestion":
		return update{Status: "loading"}, b.navigate(r.Link)
	case "viewDownload":
		return update{Status: "loading"}, nil
	case "importDownload":
		if !filepath.IsLocal(r.Link) || filepath.Clean(r.Link) != r.Link || strings.Count(r.Link, "/") > 1 || !strings.EqualFold(filepath.Ext(r.Link), ".pdf") {
			return update{}, browserError("library download")
		}
		name := filepath.Join(b.downloads, r.Link)
		if parent, err := os.Lstat(filepath.Dir(name)); err != nil || !parent.IsDir() {
			return update{}, browserError("pdf")
		}
		stat, err := os.Lstat(name)
		if err != nil || !stat.Mode().IsRegular() || stat.Size() > 64<<20 {
			return update{}, browserError("pdf")
		}
		data, err := os.ReadFile(name)
		if err != nil {
			return update{}, browserError("pdf")
		}
		return update{Status: "pdf", PDF: base64.StdEncoding.EncodeToString(data), Title: filepath.Base(r.Link)}, nil
	case "history", "removeHistory":
		return update{Status: "history", Panel: r.Panel}, nil
	}
	return update{Status: "downloads", Panel: r.Panel}, nil
}
