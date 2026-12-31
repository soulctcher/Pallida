// SPDX-License-Identifier: MPL-2.0

package main

import (
	"bytes"
	"encoding/base64"
	"fmt"
	"image/jpeg"
	"regexp"
	"strings"
)

var isID = regexp.MustCompile("^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$").MatchString

// Embed the displayed viewport as one page. Do not run web print styles,
// change scroll position, resample the JPEG or include any AppLoad controls.
func viewportPDF(image []byte) ([]byte, error) {
	config, err := jpeg.DecodeConfig(bytes.NewReader(image))
	if err != nil {
		return nil, err
	}
	w, h := config.Width, config.Height
	pw, ph := float64(w)*.75, float64(h)*.75
	var out bytes.Buffer
	out.WriteString("%PDF-1.4\n%\xe2\xe3\xcf\xd3\n")
	var offsets []int
	obj := func(s string) {
		offsets = append(offsets, out.Len())
		fmt.Fprintf(&out, "%d 0 obj\n%s\n", len(offsets), s)
	}
	obj("<< /Type /Catalog /Pages 2 0 R >>\nendobj")
	obj("<< /Type /Pages /Count 1 /Kids [3 0 R] >>\nendobj")
	obj(fmt.Sprintf("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %.2f %.2f] /Resources << /XObject << /View 4 0 R >> >> /Contents 5 0 R >>\nendobj", pw, ph))
	obj(fmt.Sprintf("<< /Type /XObject /Subtype /Image /Width %d /Height %d /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length %d >>\nstream", w, h, len(image)))
	out.Write(image)
	out.WriteString("\nendstream\nendobj\n")
	draw := fmt.Sprintf("q %.2f 0 0 %.2f 0 0 cm /View Do Q\n", pw, ph)
	obj(fmt.Sprintf("<< /Length %d >>\nstream\n%sendstream\nendobj", len(draw), draw))
	xref := out.Len()
	out.WriteString("xref\n0 6\n0000000000 65535 f \n")
	for _, p := range offsets {
		fmt.Fprintf(&out, "%010d 00000 n \n", p)
	}
	fmt.Fprintf(&out, "trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n", xref)
	return out.Bytes(), nil
}

func (b *browser) printPage(mode string) (update, error) {
	var doc struct{ Data string }
	var title struct{ Result struct{ Value string } }
	b.call("script.evaluate", object{"expression": "document.title.slice(0,100)", "target": object{"context": b.tab, "sandbox": "pallida"}, "awaitPromise": false}, &title)
	if mode == "visible" {
		var shot struct{ Data string }
		err := b.call("browsingContext.captureScreenshot", object{"context": b.tab, "origin": "viewport", "format": object{"type": "image/jpeg", "quality": 0.97}}, &shot)
		if err != nil {
			return update{}, browserError("pdf")
		}
		data, err := base64.StdEncoding.DecodeString(shot.Data)
		if err != nil {
			return update{}, browserError("pdf")
		}
		raw, err := viewportPDF(data)
		if err != nil {
			return update{}, browserError("pdf")
		}
		doc.Data = base64.StdEncoding.EncodeToString(raw)
	} else if mode == "whole" {
		err := b.call("browsingContext.print", object{"context": b.tab, "background": true, "shrinkToFit": true, "page": object{"width": 21.0, "height": 29.7}}, &doc)
		if err != nil || !strings.HasPrefix(doc.Data, "JVBERi0") {
			return update{}, browserError("pdf")
		}
	} else {
		return update{}, browserError("pdf")
	}
	return update{Status: "pdf", Title: title.Result.Value, PDF: doc.Data}, nil
}
