// SPDX-License-Identifier: MPL-2.0

package main

import (
	"encoding/base64"
	"io"
	"os"
	"path/filepath"
	"strings"
	"time"
)

func (b *browser) tools(cmd command) (update, error) {
	if cmd.Op == "print" {
		if cmd.Value == "scene" && cmd.Fields != nil {
			return b.printScene(cmd.Fields.Name)
		}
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
		return pdfFromFile(name, filepath.Base(r.Link))
	case "history", "removeHistory":
		return update{Status: "history", Panel: r.Panel}, nil
	}
	return update{Status: "downloads", Panel: r.Panel}, nil
}

func pdfFromFile(name, title string) (update, error) {
	info, err := os.Lstat(name)
	if err != nil || !info.Mode().IsRegular() {
		return update{}, browserError("library pdffile")
	}
	if info.Size() > 64<<20 {
		return update{}, browserError("library pdfsize")
	}
	file, err := os.Open(name)
	if err != nil {
		return update{}, browserError("library pdffile")
	}
	defer file.Close()
	// Avoid growing multiple copies of a large document in tablet memory.
	if current, err := file.Stat(); err != nil || !os.SameFile(info, current) || current.Size() != info.Size() {
		return update{}, browserError("library pdffile")
	}
	data := make([]byte, info.Size())
	if _, err := io.ReadFull(file, data); err != nil || !validPDF(data) {
		return update{}, browserError("library pdffile")
	}
	return update{Status: "pdf", PDF: base64.StdEncoding.EncodeToString(data), Title: title}, nil
}

// One explicit link transfer per browser. The document stays in a private
// temporary directory until the UI acknowledges completion or cancels.
type linkedPDF struct {
	dir, title string
	started    time.Time
	ready      bool
}

func (b *browser) clearLinkedPDF() {
	if b.linkedPDF != nil {
		os.RemoveAll(b.linkedPDF.dir)
		b.linkedPDF = nil
	}
}

func (b *browser) stopLinkedPDF() {
	if b.linkedPDF != nil {
		b.native.call(b.ctx, command{Op: "cancelPDF"})
		b.clearLinkedPDF()
	}
}

func (b *browser) startLinkedPDF(address, title string) (update, error) {
	dir, err := os.MkdirTemp("", "pallida-pdf-")
	if err != nil {
		return update{}, browserError("library pdftransfer")
	}
	b.linkedPDF = &linkedPDF{dir: dir, title: title, started: time.Now()}
	_, err = b.native.call(b.ctx, command{Op: "fetchPDF", Value: address, Fields: &fields{Name: filepath.Join(dir, "original.pdf")}})
	if err != nil {
		b.stopLinkedPDF()
		return update{}, err
	}
	return update{Status: "pdfTransfer"}, nil
}

func (b *browser) pdfLinkAction(op string) (update, error) {
	job := b.linkedPDF
	switch op {
	case "fetchPDF":
		link := b.target
		if job != nil || link == nil || link.pdfName == "" || link.document == "" || !validURL(link.link) {
			return update{}, browserError("library changed")
		}
		reply, err := b.native.call(b.ctx, command{Op: "pageState"})
		if err != nil {
			return update{}, err
		}
		if reply.State == nil || b.tab != link.tab || reply.State.ID != link.tab || reply.State.Document != link.document {
			return update{}, browserError("library changed")
		}
		return b.startLinkedPDF(link.link, link.pdfName)
	case "cancelPDF":
		b.stopLinkedPDF()
		return update{}, nil
	case "pollPDF":
		if job == nil {
			return update{}, nil
		}
		if time.Since(job.started) > 3*time.Minute {
			b.stopLinkedPDF()
			return update{}, browserError("library pdftransfer")
		}
		r, err := b.native.call(b.ctx, command{Op: "pollPDF"})
		if err != nil || r.Download == nil {
			b.stopLinkedPDF()
			if err != nil {
				return update{}, err
			}
			return update{}, browserError("library pdftransfer")
		}
		job.ready = r.Download.State == "complete"
		return update{Status: "pdfTransfer", Download: r.Download}, nil
	case "importLinkedPDF":
		if job == nil || !job.ready {
			return update{}, browserError("library expired")
		}
		defer b.clearLinkedPDF()
		return pdfFromFile(filepath.Join(job.dir, "original.pdf"), job.title)
	}
	return update{}, browserError("library expired")
}
