/* SPDX-License-Identifier: MPL-2.0 */
(x,y,dx) => {
    // A swipe over a wide table belongs to that table. Retain the same
    // target at its edges so a second drag can't accidentally turn a page.
    const px=x*innerWidth, py=y*innerHeight
    let hit=document.elementFromPoint(px,py)
    for (let i=0;i<8 && hit?.shadowRoot;i++) {
        const child=hit.shadowRoot.elementFromPoint(px,py)
        if (!child || child===hit) break
        hit=child
    }
    const root=document.scrollingElement
    for (let node=hit; node; node=node.parentElement || node.getRootNode().host) {
        const page=node===root
        const range=node.scrollWidth-node.clientWidth
        if (range>0) {
            const style=getComputedStyle(node)
            const overflow=style.overflowX
            if (/^(auto|scroll)$/.test(overflow) || (page && overflow==="visible")) {
                const left=style.direction==="rtl"?range+node.scrollLeft:node.scrollLeft
                if (dx) node.scrollBy({left:dx*innerWidth,behavior:"instant"})
                return JSON.stringify({root:page,left:left/innerWidth,right:(range-left)/innerWidth})
            }
        }
        if (page) break
    }
    return "null"
}
