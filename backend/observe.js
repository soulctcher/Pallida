/* SPDX-License-Identifier: MPL-2.0 */
(notify, link) => {
  // Send only boolean display hints from the isolated sandbox. Never pass
  // a URL, page text, event object or form value to the controls.
  let opening = false
  let activated = 0, routePaint = 0
  // A single-page viewer may replace an image at the same address. Give
  // each loaded picture a document-local number, without keeping its URL
  // or retaining a detached element. Zero denotes a pending or failed image.
  if (self === top) {
    const pictures = new WeakMap()
    let next = 0
    globalThis.pallidaReaderPage = image => {
      if (!image.complete || !image.naturalWidth) return 0
      if (!pictures.has(image)) {
        pictures.set(image, ++next)
        image.addEventListener("load", () => pictures.delete(image), {once:true})
      }
      return pictures.get(image)
    }
  }
  // This named BiDi sandbox is shared with the viewport query in capture().
  // Read only timestamps. Do not forward resource names or performance entries.
  if (self === top) globalThis.pallidaTimings = (start, stop, since) => {
    const clock = performance.timeOrigin
    let drawn = 0, received = 0
    if (since) {
      // Same-document views have no new Paint Timing entries. Use the first
      // animation frame following the trusted link's content change.
      if (activated >= since) drawn = routePaint
      received = stop
    } else {
      const paints = performance.getEntriesByType("paint")
      const first = paints.find(p=>p.name==="first-paint") ||
                    paints.find(p=>p.name==="first-contentful-paint")
      if (first) drawn = Math.round(clock+first.startTime)
      const nav = performance.getEntriesByType("navigation")[0]
      if (nav?.responseEnd) received = Math.round(clock+nav.responseEnd)
    }
    // Include the dependencies of this page, including images, CSS, fonts
    // and script-driven views. Ignore beacons, favicons and later polling.
    for (const entry of performance.getEntriesByType("resource")) {
      const kind = entry.initiatorType
      if (kind==="beacon" || kind==="other" || !entry.responseEnd) continue
      const begin = Math.round(clock+entry.startTime)
      if (begin < (since || start)) continue
      if (begin > stop && !["img","image","css","link","script","iframe"].includes(kind)) continue
      if (since && (kind==="fetch" || kind==="xmlhttprequest")) continue
      received = Math.max(received,Math.round(clock+entry.responseEnd))
    }
    return {drawn,received}
  }
  if (self === top) addEventListener("click", event => {
    if (!event.isTrusted || event.button !== 0 || document.hidden) return
    const path = event.composedPath()
    const anchor = path.find(node => node.matches?.("a[href],area[href],[role=link]"))
    if (anchor?.hasAttribute("download") || event.target.isContentEditable) return
    if (!anchor) {
      // Cover art and the title link are often siblings. An overlay can
      // receive the click instead of the image behind it.
      if (path.some(e => e.matches?.("input,textarea,label,select,summary"))) return
      const control = path.find(e => e.matches?.("button,[role=button]"))
      const card = path.find(e => e.matches?.("article,[role=article],li,[role=listitem]"))
      const media = "img,picture,[role=img]"
      const picture = path.some(e => e.matches?.(media)) || control?.querySelector(media)
      // An invisible hit area can cover the picture. Associate its data
      // reads with this click through the same path as any other link.
      const edge = !control && (event.clientX<innerWidth/3 || event.clientX>innerWidth*2/3) &&
        path.some(e=>e.matches?.("app-manga-reader")) &&
        document.querySelector("app-single-renderer .image-container > img#image-1")
      if (!edge && !picture && (control || !card?.querySelector("a[href],[role=link]"))) return
      if (!edge && !control && !path.some(e => e.matches?.("[tabindex]")) &&
          getComputedStyle(event.target).cursor !== "pointer" &&
          !(card && (picture || event.target.parentElement?.querySelector(media)))) return
    } else if (anchor.hasAttribute("href")) {
      const href = anchor.getAttribute("href")?.trim()
      if (!href || !URL.canParse(href, anchor.baseURI)) return
      const url = new URL(href, anchor.baseURI)
      if (url.protocol !== "https:" && url.protocol !== "http:") return
      if (href.includes("#") && url.href.split("#")[0] === location.href.split("#")[0] &&
          (!url.hash || document.getElementById(url.hash.slice(1)))) return
    }
    // Capture precedes site handlers, including ones that replace a full
    // navigation with a delayed fetch and history.pushState().
    opening = true
    activated = Date.now()
    routePaint = 0
    link(true)
  }, true)
  let pending = false
  const dirty = () => {
    if (pending || document.hidden) return
    pending = true
    setTimeout(() => { pending = false; notify(true) }, 180)
  }
  // Embedded image grids sometimes replace a tile at the end of a fade.
  // Preserve the site's own event timing in these frames. Do not inspect
  // the challenge, its images or the user's selections.
  const nativeTiming = self !== top && location.pathname.startsWith("/recaptcha/")
  const observer = new MutationObserver(changes => {
    if (opening && changes.some(c => c.type === "childList" || c.type === "characterData" ||
        c.attributeName === "src" || c.attributeName === "srcset")) {
      opening = false
      const click = activated
      requestAnimationFrame(() => { if (activated===click) routePaint=Date.now() })
      link(false)
    }
    if (nativeTiming && document.documentElement)
      document.documentElement.toggleAttribute("data-pallida-native-timing",true)
    if (changes.some(c => c.attributeName!=="style" || c.target.matches("img,canvas,picture,iframe,video") ||
        c.target.style?.backgroundImage || nativeTiming)) dirty()
  })
  observer.observe(document, {subtree:true, childList:true, characterData:true,
    attributes:true, attributeFilter:["src","srcset","sizes","style","href","class","hidden","open","aria-expanded"]})
  for (const event of ["load", "error", "scroll", "focusin", "focusout", "change",
                       "pageshow", "visibilitychange", "transitionend", "animationend"])
    addEventListener(event, dirty, true)
  // Loads may precede the composited bitmap. Bound the follow-up work
  // even on long galleries or on sites with continuous animations.
  let painted
  function settled() {
    clearTimeout(painted)
    painted=setTimeout(dirty,520)
  }
  addEventListener("load",settled,true)
  addEventListener("transitionend",settled,true)
  document.fonts?.addEventListener("loadingdone", dirty)
}
