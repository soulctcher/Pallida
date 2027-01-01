// SPDX-License-Identifier: MPL-2.0
(x,y) => {
    let doc = document, px = x * innerWidth, py = y * innerHeight, element
    for (let i = 0; i < 8; ++i) {
        element = doc.elementFromPoint(px, py)
        for (let n=0;n<8 && element?.shadowRoot;n++) {
            const child = element.shadowRoot.elementFromPoint(px,py)
            if (!child || child === element) break
            element=child
        }
        if (!element?.contentDocument) break
        const rect=element.getBoundingClientRect()
        px-=rect.left+element.clientLeft
        py-=rect.top+element.clientTop
        doc=element.contentDocument
    }
    if (!element || element.closest("input,textarea,[contenteditable=true]")) return "{}"
    const anchor=element.closest("a[href],area[href]")
    const picture=element.closest("img")
    const trim = s => (s||"").replace(/[\x00-\x1f\u202a-\u202e\u2066-\u2069]/g," ").trim()
    const link=anchor?.href
    const suggested=trim(anchor?.getAttribute("download")).slice(0,150)
    const pdfType=/^application\/pdf(?:;|$)/i.test(trim(anchor?.getAttribute("type")))
    const image=picture?.currentSrc || picture?.src
    const selection=doc.getSelection()
    return JSON.stringify({
        link:typeof link === "string" && link.length<=2048 ? link : "",
        pdfName:/\.pdf$/i.test(suggested)?suggested:pdfType?"Document.pdf":"",
        image:image?.length<=2048? image : "",
        text:trim(picture?.alt || anchor?.innerText).slice(0,120),
        selection:selection?.containsNode(element,true)?trim(selection.toString()).slice(0,300):""
    })
}
