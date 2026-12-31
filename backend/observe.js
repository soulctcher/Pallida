/* SPDX-License-Identifier: MPL-2.0 */
(notify, link) => {
  // Send only boolean display hints from the isolated sandbox. Never pass
  // a URL, page text, event object or form value to the controls.
  let opening = false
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
      if (!picture && (control || !card?.querySelector("a[href],[role=link]"))) return
      if (!control && !path.some(e => e.matches?.("[tabindex]")) &&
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
