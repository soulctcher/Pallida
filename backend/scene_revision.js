// SPDX-License-Identifier: MPL-2.0
// A reader can change the picture without navigating, changing layout or
// even replacing the <img>. Keep just a revision in the isolated sandbox.
(() => {
    let revision = 1
    const changed = () => { revision++ }
    const observer = new MutationObserver(changed)
    observer.observe(document, {subtree:true,childList:true,characterData:true,attributes:true})
    for (const event of ["load","error","resize","scroll","input","change","pageshow"])
        addEventListener(event, changed, true)
    return () => {
        if (observer.takeRecords().length) changed()
        // These surfaces can change without a DOM mutation. Capture them
        // afresh, even if their current bounding rectangles match.
        if (!document.images.length || document.images.length>260 ||
            document.querySelector("canvas,video,iframe,object,embed,animate,animateTransform") ||
            document.getAnimations().some(a=>a.playState==="running")) return ""
        let visible = false
        for (const image of document.images) {
            const r=image.getBoundingClientRect()
            if (!r.width || !r.height || r.right<=0 || r.bottom<=0 || r.left>=innerWidth || r.top>=innerHeight) continue
            if (!image.complete || !image.naturalWidth) return ""
            visible = true
        }
        return visible ? [performance.timeOrigin, revision, scrollX, scrollY, innerWidth, innerHeight].join("/") : ""
    }
})()
