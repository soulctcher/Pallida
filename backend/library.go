// SPDX-License-Identifier: MPL-2.0

package main

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"net/url"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"time"
	"unicode"
)

const libraryRoot = "/home/root/.local/share/remarkable/xochitl"
const defaultFolder = "Pallida PDFs"

type metadata struct {
	Name    string `json:"visibleName"`
	Parent  string `json:"parent"`
	Type    string `json:"type"`
	Deleted bool   `json:"deleted"`
}
type catalog map[string]metadata

// Read folder metadata only. Xochitl is the sole writer to its library.
// Never use an ID or path supplied by the browser to access the tablet.
func scanLibrary(root string, changedAfter time.Time) (catalog, error) {
	entries, err := os.ReadDir(root)
	if err != nil {
		return nil, err
	}
	items := catalog{}
	for _, item := range entries {
		id, ok := strings.CutSuffix(item.Name(), ".metadata")
		if !ok || !isID(id) || !item.Type().IsRegular() {
			continue
		}
		st, err := item.Info()
		if err != nil || st.Size() > 1024*1024 || st.ModTime().Before(changedAfter) {
			continue
		}
		data, err := os.ReadFile(filepath.Join(root, item.Name()))
		var info metadata
		if err != nil || json.Unmarshal(data, &info) != nil || info.Deleted || info.Parent == "trash" {
			continue
		}
		if !changedAfter.IsZero() || info.Type == "CollectionType" {
			items[id] = info
		}
	}
	return items, nil
}
func (c catalog) folder(id string) string {
	if id == "" {
		return defaultFolder
	}
	if id == "root" {
		return "My files"
	}
	parts := []string{}
	for id != "" {
		info, ok := c[id]
		if !ok || info.Type != "CollectionType" || len(parts) >= 64 {
			return ""
		}
		parts = append([]string{info.Name}, parts...)
		id = info.Parent
	}
	return strings.Join(parts, " / ")
}
func (c catalog) target(choice string) (string, bool) {
	if choice == "" {
		for id, info := range c {
			if info.Parent == "" && info.Name == defaultFolder && info.Type == "CollectionType" {
				return id, true
			}
		}
		return "create", true
	}
	if choice == "root" {
		return "", true
	}
	return choice, c.folder(choice) != ""
}
func (c catalog) page(n int) *records {
	var items []record
	for id, info := range c {
		if c.folder(id) == "" || (info.Parent == "" && info.Name == defaultFolder) {
			continue
		}
		caption := "My files"
		if info.Parent != "" {
			caption = c.folder(info.Parent)
		}
		if len([]rune(caption)) > 170 {
			caption = "…" + string([]rune(caption)[len([]rune(caption))-169:])
		}
		items = append(items, record{Key: id, Title: info.Name, Caption: caption})
	}
	sort.Slice(items, func(i, j int) bool {
		if items[i].Caption == items[j].Caption {
			return items[i].Title < items[j].Title
		}
		return items[i].Caption < items[j].Caption
	})
	items = append([]record{{Key: "", Title: defaultFolder, Caption: "Default · My files"}, {Key: "root", Title: "My files", Caption: "Top level"}}, items...)
	n = min(max(0, n), (len(items)-1)/5)
	return &records{Page: n, Total: len(items), Items: items[n*5 : min(n*5+5, len(items))], More: (n+1)*5 < len(items)}
}

type pdfImport struct {
	title, target, staged string
	since                 time.Time
}

func pdfTitle(title string) string {
	if strings.EqualFold(filepath.Ext(title), ".pdf") {
		title = title[:len(title)-4]
	}
	name := strings.Map(func(r rune) rune {
		if unicode.IsControl(r) || unicode.Is(unicode.Cf, r) || strings.ContainsRune("/\\:*?\"<>|", r) {
			return ' '
		}
		return r
	}, title)
	name = strings.Trim(name, ". ")
	if name == "" {
		name = "Pallida"
	}
	for len(name) > 125 {
		name = string([]rune(name)[:len([]rune(name))-1])
	}
	return name
}

func validPDF(data []byte) bool {
	return len(data) <= 64<<20 && bytes.HasPrefix(data, []byte("%PDF-")) && bytes.Contains(data[max(0, len(data)-4096):], []byte("%%EOF"))
}

func stagePDF(dir string, msg update, target string) (*pdfImport, update) {
	data, err := base64.StdEncoding.DecodeString(msg.PDF)
	if err != nil || !validPDF(data) {
		return nil, update{Error: "Invalid PDF or larger than 64 MiB."}
	}
	name := pdfTitle(msg.Title) + " " + time.Now().Format("2006-01-02 15.04.05.000")
	path := filepath.Join(dir, name+".pdf")
	if err = os.WriteFile(path, data, 0600); err != nil {
		return nil, update{Error: "Could not stage the PDF. Check free space."}
	}
	task := &pdfImport{title: name, target: target, staged: path, since: time.Now().Add(-2 * time.Second)}
	return task, update{Status: "importPDF", Target: target, Image: (&url.URL{Scheme: "file", Path: path}).String()}
}
func (job pdfImport) finished(root string) bool {
	items, err := scanLibrary(root, job.since)
	if err != nil {
		return false
	}
	for id, meta := range items {
		if meta.Type != "DocumentType" || meta.Parent != job.target || strings.TrimSuffix(meta.Name, ".pdf") != job.title {
			continue
		}
		if info, err := os.Stat(filepath.Join(root, id+".pdf")); err == nil && info.Size() > 0 {
			return true
		}
	}
	return false
}
