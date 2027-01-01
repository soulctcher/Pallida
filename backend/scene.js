// SPDX-License-Identifier: MPL-2.0
// Runs only in the isolated developer sandbox. Return data, never markup,
// page URLs, input values, or page-supplied paths. Gecko keeps hit testing.
((forced = false) => {
    const w = innerWidth, h = innerHeight, parts = []
    let nodes = 0, chars = 0, reads = 0
    const crops = [], spans = new Map()
    // A simplified style can coexist with a real omission. Never let a
    // later shadow or transform clear the reason a page is incomplete.
    let partial = "", simplifiedEffects = false
    const viewport = {left:0,top:0,right:w,bottom:h,lastLine:Infinity}
    let clip = viewport
    const stop = reason => { throw reason }
    const round = v => Math.round(v * 64) / 64
    const visible = r => r.width > 0 && r.height > 0 && r.bottom > clip.top && r.right > clip.left && r.top < clip.bottom && r.left < clip.right
    const bounds = r => ({x:round(r.left), y:round(r.top), w:round(r.width), h:round(r.height)})
    const clipped = r => {
        const x = Math.max(clip.left, Math.floor(r.left)), y = Math.max(clip.top, Math.floor(r.top))
        return {x, y, w:Math.min(clip.right, Math.ceil(r.right))-x, h:Math.min(clip.bottom, Math.ceil(r.bottom))-y}
    }
    const area = p => p.w*p.h
    const overlaps = (a,b) => Math.min(a.x+a.w,b.x+b.w)>Math.max(a.x,b.x) &&
                               Math.min(a.y+a.h,b.y+b.h)>Math.max(a.y,b.y)
    function union(a,b) {
        const x=Math.min(a.x,b.x), y=Math.min(a.y,b.y)
        return {x,y,w:Math.max(a.x+a.w,b.x+b.w)-x,h:Math.max(a.y+a.h,b.y+b.h)-y}
    }
    function raster(r, pad=0) {
        if (!visible(r)) return
        const box=clipped({left:r.left-pad,top:r.top-pad,right:r.right+pad,bottom:r.bottom+pad})
        // Only Compare may switch to the reference frame. Native sends
        // the measured region to the memory-aware tile capture path.
        if (!forced && (area(box)>w*h*.7 || crops.length>=70)) stop("images")
        // Adjacent thumbnails can share a capture without including the
        // heading above or the next row. Bound the gaps to avoid large slabs.
        if (box.h >= 32) {
            const row=crops.find(b=>Math.abs(b.y-box.y)<2 && Math.abs(b.h-box.h)<2 &&
                Math.max(b.x-box.x-box.w,box.x-b.x-b.w) <= Math.min(48,w*.04))
            if (row) {
                Object.assign(row,union(row,box))
                return
            }
        }
        if (forced && parts.length+crops.length>=260) stop("complex")
        crops.push(box)
    }
    // One request per image can cost more than a full frame. Coalesce
    // adjacent regions without swallowing intervening native text.
    function finish() {
        let active=parts
        if (crops.length) {
            const lines=forced ? parts.filter(p=>p.kind==="text") : []
            // An image or floating panel touching just the end of a line
            // must not turn the whole heading and nearby lines into pixels.
            // Resolve these edges before combining any more image regions.
            for (const [line,span] of spans) {
                if (parts.length+crops.length>=260) break
                let edge=Infinity
                for (const b of crops) if (overlaps(line,b)) edge=Math.min(edge,b.x)
                if (edge===Infinity || edge<=line.x+line.w*.75) continue
                const prefix=beforeEdge(span,line.x,edge)
                if (!prefix) continue
                crops.push(clipped({left:Math.ceil(prefix.rect.right),right:line.x+line.w,
                    top:line.y,bottom:line.y+line.h}))
                line.w=round(prefix.rect.width)
                line.text=words(span.node,span.start,prefix.end)
            }
            for (let k=0;k<80;k++) {
                let cost=w*h*(crops.length>5 ? .04 : .008), pair
                for (let i=0;i<crops.length;i++) for (let j=0;j<i;j++) {
                    const u=union(crops[i],crops[j])
                    const extra=area(u)-area(crops[i])-area(crops[j])
                    if (extra>=cost) continue
                    // Overlapping crops can still enclose a new corner of text.
                    if (forced && area(u)>Math.max(area(crops[i]),area(crops[j])) && lines.some(p=>
                        overlaps(p,u) && !overlaps(p,crops[i]) && !overlaps(p,crops[j]))) continue
                    cost=extra;pair={i,j,u}
                }
                if (pair && (!forced || area(pair.u)<=w*h*.7 ||
                     area(pair.u)===Math.max(area(crops[pair.i]),area(crops[pair.j])))) {
                    crops[pair.j]=pair.u
                    crops.splice(pair.i,1)
                    continue
                }
                if (!forced && crops.length>6) stop("images")
                const prev=active.length
                active=active.filter(p=>{
                    if (p.kind!=="text") return true
                    const idx=crops.findIndex(b=>overlaps(b,p))
                    if (idx<0) return true
                    crops[idx]=union(crops[idx],clipped({left:p.x,top:p.y,right:p.x+p.w,bottom:p.y+p.h}))
                    return false
                })
                if (active.length===prev) break
            }
            if (!forced && crops.reduce((sum,b)=>sum+area(b),0)>w*h*.89) stop("images")
            active=active.filter(p=>p.kind==="missing" || !crops.some(b=>b.x<=p.x && b.y<=p.y && b.x+b.w>=p.x+p.w && b.y+b.h>=p.y+p.h))
            for (const b of crops) active.push({kind:"image",...b})
        }
        if (!active.some(p=>p.kind==="text" || (forced && (p.kind==="image" || p.kind==="missing")))) stop(partial || "noText")
        return active
    }
    const solids = new Map()
    function color(value,opacity=1) {
        if (value === "rgba(0, 0, 0, 0)") return ""
        if (opacity===1 && solids.has(value)) return solids.get(value)
        if (!/^rgba?\(\d+, \d+, \d+(, [\d.]+)?\)$/.test(value)) {
            if (!forced) stop("effects")
            simplifiedEffects=true
            return "#333333"
        }
        const rgb = value.match(/[\d.]+/g).map(Number)
        const alpha = opacity*(rgb[3]??1)
        if (alpha===0) return ""
        const result = "#" + rgb.slice(0,3).map((n,i) => {
            const base = parseInt(paper.slice(1+2*i,3+2*i),16)
            return Math.round(n*alpha+base*(1-alpha)).toString(16).padStart(2,"0")
        }).join("")
        if (alpha===1) solids.set(value,result)
        return result
    }
    function add(p) {
        if (p.x>=w || p.y>=h || p.x+p.w<=0 || p.y+p.h<=0) return
        // A single oversized heading or CSS border must not invalidate the
        // other records. Capture its visible portion within the same budget.
        if (forced && (Math.max(p.w,p.h)>65536 || p.x< -65536 || p.y< -65536 ||
            p.kind==="text" && (!(p.size>0 && p.size<=256) || !(p.weight>=1 && p.weight<=1000)) ||
            p.stroke && !(p.thickness>0 && p.thickness<=256) || p.radius>65536)) {
            raster({left:p.x,top:p.y,right:p.x+p.w,bottom:p.y+p.h,width:p.w,height:p.h})
            if (p.kind==="text") partial="typography"
            else simplifiedEffects=true
            return
        }
        if (clip!==viewport && p.kind==="rect") {
            const box=clipped({left:p.x,top:p.y,right:p.x+p.w,bottom:p.y+p.h})
            if (p.x<clip.left || p.y<clip.top || p.x+p.w>clip.right || p.y+p.h>clip.bottom) {
                if (p.stroke || p.radius) {raster({left:p.x,top:p.y,right:p.x+p.w,bottom:p.y+p.h,width:p.w,height:p.h});return}
                Object.assign(p,box)
            }
        }
        if (parts.length + (forced ? crops.length : 0) >= 260) stop("complex")
        if (p.w > 0 && p.h > 0) parts.push(p)
    }
    function family(s) {
        const first = s.fontFamily.split(",")[0].trim().replace(/^["']|["']$/g, "")
        const generic = /mono|courier|consolas/i.test(s.fontFamily) ? "mono" :
                        /sans|arial|helvetica|system-ui/i.test(s.fontFamily) ? "sans" : "serif"
        return {family:/^[a-zA-Z0-9 -]{1,52}$/.test(first) && !/^(sans-serif|serif|monospace|system-ui)$/i.test(first) ? first : "", generic}
    }
    // A card can have a single, empty link stretched over its heading and
    // excerpt. It receives taps but does not paint over the words. Check
    // this once per link, without changing the live page's hit testing.
    const links = new Map()
    function clearLink(e) {
        if (!e.matches("a[href]") || e.shadowRoot || e.childNodes.length>8) return false
        const s=getComputedStyle(e)
        if (s.position!=="absolute" || s.backgroundColor!=="rgba(0, 0, 0, 0)" ||
            s.backgroundImage!=="none" || s.borderWidth!=="0px" || s.outlineStyle!=="none" ||
            s.boxShadow!=="none" || s.filter!=="none" || s.backdropFilter!=="none" ||
            s.mixBlendMode!=="normal" || s.transform!=="none" || s.display!=="block") return false
        for (const pseudo of ["::before","::after"])
            if (!["normal","none"].includes(getComputedStyle(e,pseudo).content)) return false
        for (const child of e.childNodes) {
            if (child.nodeType===8 || child.nodeType===3 && !child.data.trim()) continue
            if (child.nodeType!==1) return false
            const label=getComputedStyle(child)
            if (label.display==="none" || label.clipPath==="inset(50%)" && label.overflow==="hidden") continue
            return false
        }
        return true
    }
    function exposed(tree,parent,x,y) {
        const top=tree.elementFromPoint(x,y)
        if (top===parent) return true
        if (!top || !top.parentElement || !top.parentElement.contains(parent)) return false
        if (!links.has(top)) links.set(top,clearLink(top))
        if (!links.get(top)) return false
        // Non-interactive paragraphs pass hits to the nearest interactive
        // ancestor. An intervening sibling, button or mask is still a cover.
        let target=parent
        while (target && target!==top.parentElement && getComputedStyle(target).pointerEvents==="none")
            target=target.parentElement
        return target && tree.elementsFromPoint(x,y)[1]===target
    }
    const words=(node,start,last)=>node.data.slice(start,last).replace(/[ \t\r\n\f]+/g," ").trimEnd()
    // Keep complete words up to a space clear of an ellipsis or overlap.
    // Measure the original range so collapsed spaces keep their positions.
    function beforeEdge({node,start,last},left,limit) {
        const range=new Range(), raw=node.data
        range.setStart(node,start)
        for (let i=0; i<10 && last>start && reads<2800; i++) {
            range.setEnd(node,last)
            reads++
            const prefix=range.getClientRects()[0]
            if (prefix && prefix.width>0 && prefix.right<=limit && Math.abs(prefix.left-left)<.5)
                return {rect:prefix,end:last}
            last=raw.lastIndexOf(" ",last-1)
            while (last>start && raw[last-1]===" ") last--
        }
    }
    // Range rectangles do not include string offsets. Locate line ends with
    // bounded range probes. Keep a whole run together for ligatures/shaping.
    function text(node, s) {
        const raw = node.data
        if (!raw.trim()) return
        if (forced && raw.length>8192) {
            const range=new Range()
            range.selectNodeContents(node)
            raster(range.getBoundingClientRect())
            partial="typography"
            return
        }
        if (raw.length > 8192 || (chars += raw.length) > 20000) stop("complex")
        if (s.textShadow !== "none" ||
            s.writingMode !== "horizontal-tb" || s.whiteSpace.startsWith("pre") ||
            !["none","uppercase","lowercase"].includes(s.textTransform)) {
            const selection=new Range()
            selection.selectNodeContents(node)
            raster(selection.getBoundingClientRect(),1)
            return
        }
        const c = color(s.color, Number(s.opacity))
        if (!c) return
        const style = {...family(s), c, size:round(parseFloat(s.fontSize)),
            weight:Math.round(parseFloat(s.fontWeight)), italic:s.fontStyle !== "normal",
            underline:s.textDecorationLine.includes("underline")}
        const range = new Range()
        const boxes = (a,b) => {
            if (++reads > 2800) stop("complex")
            range.setStart(node,a)
            range.setEnd(node,b)
            return range.getClientRects()
        }
        let start = 0
        while (start < raw.length) {
            while (start < raw.length && /[ \t\r\n\f]/.test(raw[start])) start++
            if (start === raw.length) break
            let end = raw.length
            const all = boxes(start,end)
            if (!all.length || all[0].top >= h || clip.lastLine<h && all[0].top>=clip.bottom) return
            if (all.length > 1) {
                let lo = start+1, hi = end
                while (hi-lo > 1) {
                    const mid = (hi+lo) >> 1
                    if (boxes(start,mid).length > 1) hi = mid
                    else lo = mid
                }
                end = lo
            }
            let last = end
            while (last > start && /[ \t\r\n\f]/.test(raw[last-1])) last--
            let r = all.length===1 && last===raw.length ? all[0] : boxes(start,last)[0]
            if (r && visible(r)) {
                let readable=r.left>=clip.left-.5 && r.right<=clip.right+.5 && r.top>=clip.top-.5 && r.bottom<=clip.bottom+.5 && !/[\u202a-\u202e\u2066-\u2069]/.test(raw.slice(start,last))
                // Do not return words hidden under other elements or a mask.
                const y = (Math.max(0,r.top)+Math.min(h,r.bottom))/2
                const simple=s.direction==="ltr" && !style.italic && s.textTransform==="none"
                if (y>=clip.lastLine) {
                    // The range can include text replaced by the ellipsis.
                    const prefix=readable && simple && Math.abs(r.left-clip.left)<1 &&
                        beforeEdge({node,start,last},r.left,clip.right-2*style.size)
                    const split=prefix ? Math.ceil(prefix.rect.right) : clip.left
                    raster({left:split,right:clip.right,top:r.top,bottom:r.bottom,width:clip.right-split,height:r.height})
                    if (!prefix) {start=end;continue}
                    r=prefix.rect
                    last=prefix.end
                }
                let t=words(node,start,last)
                if (!t) {start=end;continue}
                if (s.textTransform==="uppercase") t=t.toUpperCase()
                if (s.textTransform==="lowercase") t=t.toLowerCase()
                const tree = node.getRootNode()
                for (const f of r.width<100 ? [.5] : [.05,.5,.95]) {
                    if (!exposed(tree,node.parentElement,r.left+r.width*f,y)) {readable=false;break}
                }
                if (readable) {
                    const line={kind:"text", ...bounds(r), ...style, text:t}
                    add(line)
                    if (forced && simple && t.includes(" ")) spans.set(line,{node,start,last})
                } else raster(r)
            }
            start = end
        }
    }
    function walk(e) {
        if (++nodes > 1800) stop("complex")
        if (e.matches("script,style,noscript,template,head")) return
        if (e.localName==="slot") {
            for (const node of e.assignedNodes({flatten:true})) {
                if (node.nodeType===1) walk(node)
                else if (node.nodeType===3) text(node,getComputedStyle(e))
            }
            return
        }
        const r = e.getBoundingClientRect()
        if (r.width && r.height && !visible(r) && e!==document.body && e!==document.documentElement) return
        const s = getComputedStyle(e)
        if (s.display === "none" || s.visibility !== "visible" || s.opacity === "0" || s.contentVisibility === "hidden") return
        if (e !== document.body && e !== document.documentElement && !visible(r) && s.display !== "contents") {
            if (s.overflow === "visible" && e.childElementCount && (!r.width || !r.height)) {
                for (const child of e.children) walk(child)
            }
            return
        }
        if (e.isContentEditable || e.matches("input[type=password],dialog")) stop("interactive")
        if (forced && e.localName==="img" && e.complete && !e.naturalWidth && visible(r)) {
            partial="load"
            add({kind:"missing",reason:"load",...clipped(r)})
            return
        }
        if (e.matches("input,select,textarea,button,video,audio,iframe,object,embed,img,svg,canvas")) {
            raster(r)
            return
        }
        // Scrollable application shells can fill most of the window. Clip
        // their descendants to the scrollport instead of rasterizing it.
        const container = e.childElementCount && r.width>w*.55 && r.height>h*.6
        // A transformed wrapper may have only a direct text node. Traverse
        // children at their measured positions even without a box model
        // we can reproduce. Masks and filters must keep their visible pixels.
        const descend = forced && (e.childElementCount || Array.from(e.childNodes).some(
            n=>n.nodeType===3 && n.data.trim())) && s.clipPath==="none" &&
            s.maskImage==="none" && s.clip==="auto" && s.filter==="none"
        if (s.transform !== "none" || (s.opacity !== "1" && e.childElementCount>0) || s.filter !== "none" ||
            s.clipPath !== "none" || s.maskImage !== "none" || s.mixBlendMode !== "normal" ||
            s.backgroundImage !== "none" || s.boxShadow !== "none" || (!container && s.position === "fixed") ||
            s.position === "sticky" || s.clip !== "auto") {
            if (!descend) {
                raster(r,s.boxShadow!=="none"?4:0)
                return
            }
            // Descend through a large styled wrapper in forced mode. Keep
            // the children's measured positions even if the effect is lost.
            if (s.backgroundImage.includes("url(")) partial="layout"
            else simplifiedEffects=true
        }
        if (e.matches("li") && s.listStyleType !== "none")
            raster({left:r.left-28,top:r.top,right:r.left,bottom:r.top+parseFloat(s.fontSize)*1.6,width:28,height:24})
        for (const pseudo of ["::before","::after"]) {
            const value = getComputedStyle(e,pseudo).content
            if (value !== "none" && value !== "normal" && value!=='""') {
                if (!descend) {raster(r);return}
                // Generated content can include text that has no DOM node.
                partial="layout"
            }
        }
        const clamp = s.webkitLineClamp && s.webkitLineClamp!=="none" && s.overflowY!=="visible"
        const scrollport = e !== document.documentElement && e !== document.body &&
            ((s.overflowX !== "visible" && e.scrollWidth > e.clientWidth) ||
             (s.overflowY !== "visible" && e.scrollHeight > e.clientHeight) || clamp)
        if (scrollport && !container && !descend) {raster(r);return}
        if (visible(r)) {
            const c = e === document.documentElement || (e === document.body && !rootColor) ?
                "" : color(s.backgroundColor,Number(s.opacity))
            const uniform = s.borderStyle==="solid" && /^[.\d]+px$/.test(s.borderWidth) && !s.borderColor.includes(") ")
            const stroke = uniform ? color(s.borderTopColor) : ""
            if (c || stroke) {
                for (const box of e.getClientRects()) if (visible(box)) {
                    const radius = parseFloat(s.borderTopLeftRadius)||0
                    add({kind:"rect", ...bounds(box), c, stroke, thickness:stroke ? parseFloat(s.borderWidth) : 0,
                        radius:s.borderTopLeftRadius.endsWith("%") ? Math.min(box.width,box.height)*radius/100 : radius})
                }
            }
            if (!uniform && s.borderWidth!=="0px") for (const edge of ["Top","Right","Bottom","Left"]) {
                const k = "border"+edge, thickness = parseFloat(s[k+"Width"])
                if (!thickness) continue
                if (s[k+"Style"] !== "solid") {
                    if (!descend) {raster(r);return}
                    simplifiedEffects=true
                    continue
                }
                const c = color(s[k+"Color"])
                if (!c) continue
                const b = bounds(r)
                if (edge === "Bottom") b.y = round(r.bottom-thickness)
                if (edge === "Right") b.x = round(r.right-thickness)
                if (edge === "Left" || edge === "Right") b.w = thickness
                else b.h = thickness
                add({kind:"rect", ...b, c})
            }
        }
        const parentClip=clip
        if (scrollport) {
            const left=Math.round(r.left+e.clientLeft), top=Math.round(r.top+e.clientTop)
            clip={left:Math.max(left,clip.left),top:Math.max(top,clip.top),lastLine:clip.lastLine,
                  right:Math.min(left+e.clientWidth,clip.right),bottom:Math.min(top+e.clientHeight,clip.bottom)}
            if (clamp && e.scrollHeight>e.clientHeight)
                clip.lastLine=Math.min(clip.lastLine,top+e.clientHeight-(parseFloat(s.lineHeight)||parseFloat(s.fontSize)*1.2))
        }
        for (const child of (e.shadowRoot || e).childNodes) {
            const before=clip
            try {
                if (child.nodeType === 3) text(child,s)
                else if (child.nodeType === 1) walk(child)
            } catch (error) {
                if (!forced || typeof error==="string") throw error
                partial="layout"
                if (child.nodeType===1) {
                    const box=child.getBoundingClientRect()
                    if (visible(box)) add({kind:"missing",reason:"layout",...clipped(box)})
                }
            } finally {clip=before}
        }
        clip=parentClip
    }
    let rootColor, paper="#ffffff"
    try {
        if (!document.body || !/^https?:$/.test(location.protocol)) stop("page")
        if (document.querySelector("input[type=password], [contenteditable=true]")) stop("interactive")
        rootColor = color(getComputedStyle(document.documentElement).backgroundColor)
        paper = rootColor || color(getComputedStyle(document.body).backgroundColor) || "#ffffff"
        try {
            walk(document.documentElement)
        } catch (error) {
            // Return a bounded prefix for large pages. Never keep a
            // partial result for protected content or unexpected errors.
            if (!forced || error!=="complex") throw error
            partial="complex"
            clip=viewport
        }
        const result={w,h,paper,parts:finish()}
        if (partial) result.partial=partial
        if (simplifiedEffects) result.simplifiedEffects=true
        let data=JSON.stringify(result)
        // Retain useful output on very dense pages instead of discarding
        // the entire scene at the protocol's 60 KiB metadata limit.
        if (forced && data.length>20000) {
            const encoder=new TextEncoder()
            while (encoder.encode(data).length>60*1024 && result.parts.length>1) {
                result.partial="complex"
                result.parts.length=Math.floor(result.parts.length*.9)
                data=JSON.stringify(result)
            }
        }
        return data
    } catch (error) {
        return typeof error === "string" ? error : "complex"
    }
})
