/* SPDX-License-Identifier: MPL-2.0 */
notify => {
  // A page can only invalidate the display. Never forward content, form
  // values or events from a frame to the controls.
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
