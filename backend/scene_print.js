// SPDX-License-Identifier: MPL-2.0
// Build a temporary, offline print sheet from drawing records. Never edit the
// original page, import its CSS, fetch assets, or parse its strings as markup.
async data => {
    if (location.href !== "about:blank" || document.body.childElementCount) return false
    const scene = JSON.parse(data)
    document.title = "Pallida"
    const style = document.createElement("style")
    style.textContent = "@page { margin:0 } html,body { margin:0; overflow:hidden; print-color-adjust:exact }"
    document.head.appendChild(style)
    const root = document.body
    Object.assign(root.style,{backgroundColor:scene.paper,width:scene.w+"px",height:scene.h+"px",position:"relative"})
    const letters = [], images = []
    for (const p of scene.parts) {
        const el = document.createElement(p.kind === "image" ? "img" : "div")
        Object.assign(el.style,{position:"absolute",top:p.y+"px",left:p.x+"px",width:p.w+"px",height:p.h+"px"})
        root.appendChild(el)
        if (p.kind === "text") {
            const family = {sans:"sans-serif",mono:"monospace",serif:"serif"}[p.generic]
            el.textContent = p.text
            Object.assign(el.style,{whiteSpace:"pre",width:"max-content",color:p.c,
                fontSize:p.size+"px",lineHeight:p.h+"px",fontWeight:String(p.weight),
                fontFamily:(p.family ? '"'+p.family+'", ' : "")+family,
                fontStyle:p.italic?"italic":"normal",textDecoration:p.underline?"underline":"none",
                transformOrigin:"left center"})
            letters.push([el,p.w])
        } else if (p.kind === "rect") {
            el.style.backgroundColor = p.c || "transparent"
            el.style.boxSizing = "border-box"
            if (p.stroke) el.style.border = p.thickness+"px solid "+p.stroke
            el.style.borderRadius = (p.radius||0)+"px"
        } else {
            el.src = "data:image/jpeg;base64," + p.jpeg
            images.push(el.decode())
        }
    }
    await Promise.all(images)
    await document.fonts.ready
    const ratios = letters.map(([el,w]) => w / el.getBoundingClientRect().width)
    letters.forEach(([el],i) => el.style.transform="scaleX("+ratios[i]+")")
    return ratios.every(n => Number.isFinite(n) && n > 0)
}
