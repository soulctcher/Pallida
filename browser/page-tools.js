// SPDX-License-Identifier: MPL-2.0
// Included inside the AutoConfig startup observer. Only browser chrome can
// provide a connection state. Never infer trust from page text or a URL.
    const {ContentBlockingAllowList: exceptions} = ChromeUtils.importESModule(
      "moz-src:///toolkit/components/antitracking/ContentBlockingAllowList.sys.mjs")
    const {SitePermissions} = ChromeUtils.importESModule("resource:///modules/SitePermissions.sys.mjs")
    // Measure in browser chrome, independent of page scripts and screenshot
    // polling. Share only millisecond timestamps and a per-run sequence.
    let serial = 0, measure = null
    function beginLoad(browser, started, route) {
      measure = PrivateBrowsingUtils.isBrowserPrivate(browser) ? null :
        {browser, serial:++serial, started, route, loaded:0}
    }
    function routeLoad(doc, busy) {
      const b = current()
      if (b.browsingContext.currentWindowGlobal?.innerWindowId !== doc ||
          b.webProgress?.isLoadingDocument || !navigation) return
      if (busy) {
        // A click can precede the first request by a significant interval.
        // Use the click only for correlation, not as the request's timestamp.
        if (measure?.browser !== b || !measure.route || measure.since !== navigation.since) {
          let first = Infinity
          for (const read of reads.values()) {
            if (read.doc === doc && read.start >= navigation.since && read.start <= navigation.until)
              first = Math.min(first,read.start)
          }
          if (!Number.isFinite(first)) return
          beginLoad(b,first,true)
          if (measure) measure.since = navigation.since
        } else measure.loaded = 0
      } else if (measure?.browser === b && measure.route && measure.since === navigation.since) {
        measure.loaded = Date.now()
      }
    }
    // A page can paint many times before its network load finishes.
    // Follow the same top-level network notifications as the toolbar.
    const progressListener = {
      onStateChange(browser, progress, request, flags, status) {
        const p = I.nsIWebProgressListener
        if (progress?.isTopLevel && (flags & p.STATE_IS_NETWORK) &&
            (flags & (p.STATE_START | p.STATE_STOP)) && browser === current()) {
          if (flags & p.STATE_START) {
            navigation = null
            beginLoad(browser,Date.now(),false)
          } else if (measure?.browser === browser && !measure.route && !measure.loaded) {
            if (Components.isSuccessCode(status)) measure.loaded = Date.now()
            else measure = null
          }
          send({event:"loadChanged"})
        }
      }
    }
    function watchWindow(w) {
      w.gBrowser.addTabsProgressListener(progressListener)
    }
    for (const w of windows()) watchWindow(w)
    Services.obs.addObserver(watchWindow,"browser-delayed-startup-finished")

    // Client-side navigation can fetch the next view before changing the
    // address. Retain only IDs and start times for outstanding data reads.
    // No request bodies, headers or addresses leave the browser.
    const reads = new Map()
    let navigation = null
    function pendingView(doc) {
      if (!navigation || navigation.doc !== doc || Date.now() > navigation.since + 45000) return false
      for (const read of reads.values()) {
        if (read.doc === doc && read.start >= navigation.since && read.start <= navigation.until) return true
      }
      return false
    }
    function linkActivated({value,since}) {
      const b = current(), now = Date.now()
      if (value !== NavigableManager.getIdForBrowser(b) || !(since > 0) || now - since > 3000) return {}
      const doc = b.browsingContext.currentWindowGlobal?.innerWindowId
      if (!doc) return {}
      navigation = {doc, since, until:now + 1200}
      if (pendingView(doc)) { routeLoad(doc,true); send({event:"loadChanged"}) }
      return {}
    }
    function dataRequest(subject, topic) {
      if (topic === "http-on-stop-request" && !reads.size) return
      const channel = subject.QueryInterface(I.nsIHttpChannel)
      const id = channel.channelId
      if (topic === "http-on-stop-request") {
        const read = reads.get(id)
        if (!read) return
        reads.delete(id)
        if (navigation?.doc === read.doc && read.start >= navigation.since && read.start <= navigation.until) {
          // Include a follow-up read issued by a route resolver.
          navigation.until = Math.min(navigation.since + 5000, Math.max(navigation.until, Date.now()+300))
          if (!pendingView(read.doc)) { routeLoad(read.doc,false); send({event:"loadChanged"}) }
        }
        return
      }
      const info = channel.loadInfo, type = info.externalContentPolicyType
      if (type !== I.nsIContentPolicy.TYPE_XMLHTTPREQUEST && type !== I.nsIContentPolicy.TYPE_FETCH) return
      if (channel.requestMethod !== "GET" || reads.size >= 64) return
      const doc = info.innerWindowID
      if (!doc || doc !== current().browsingContext.currentWindowGlobal?.innerWindowId) return
      const wasLoading = pendingView(doc)
      reads.set(id,{doc,start:Date.now()})
      if (!wasLoading && pendingView(doc)) { routeLoad(doc,true); send({event:"loadChanged"}) }
    }
    const dataTopics = ["http-on-modify-request","http-on-stop-request"]
    for (const topic of dataTopics) Services.obs.addObserver(dataRequest,topic)

    function pageState(browser = current()) {
      const uri = browser.currentURI
      const id = NavigableManager.getIdForBrowser(browser)
      const document = String(browser.browsingContext.currentWindowGlobal?.innerWindowId || "")
      const zoom = Math.round(100 * (browser.fullZoom || 1))
      let security = ""
      if (uri?.schemeIs("https") || uri?.schemeIs("http")) {
        security = "insecure"
        try {
          const p = I.nsIWebProgressListener
          const ui = browser.securityUI, state = ui.state, info = ui.secInfo
          const rejected = p.STATE_IS_BROKEN | p.STATE_IS_INSECURE | p.STATE_CERT_USER_OVERRIDDEN |
            p.STATE_LOADED_MIXED_ACTIVE_CONTENT | p.STATE_LOADED_MIXED_DISPLAY_CONTENT
          if (browser.documentURI?.scheme === "https" && uri.schemeIs("https") &&
              document && (state & p.STATE_IS_SECURE) && !(state & rejected) &&
              info?.serverCert && !info.errorCode && !info.isUntrusted && !info.isDomainMismatch &&
              !info.isNotValidAtThisTime) security = "secure"
        } catch {} // Missing or changing security state stays unverified.
      }
      const loading = !!browser.webProgress?.isLoadingDocument || pendingView(browser.browsingContext.currentWindowGlobal?.innerWindowId)
      if (measure && browser !== measure.browser) measure = null
      const timing = !loading && measure?.loaded && (uri?.schemeIs("https") || uri?.schemeIs("http")) ?
        {serial:measure.serial, started:measure.started, loaded:measure.loaded, route:measure.route,
         since:measure.since} : undefined
      return {id, document, url:uri?.spec.slice(0,8192), security, zoom, loading, timing}
    }

    async function identity({op,value}) {
      const b = current(), state = pageState(b)
      if (!state.security || !state.document || state.document !== value) return {error:"changed"}
      const secure = state.security === "secure"
      const canProtect = secure && exceptions.canHandle(b)
      const permissions = SitePermissions.getAllForBrowser(b).filter(p =>
        [SitePermissions.SCOPE_SESSION,SitePermissions.SCOPE_PERSISTENT,SitePermissions.SCOPE_TEMPORARY].includes(p.scope)
        && !p.id.startsWith("trackingprotection"))
      if (op==="tracking") {
        if (!canProtect) return {error:"changed"}
        if (exceptions.includes(b)) exceptions.remove(b)
        else exceptions.add(b)
        b.reload()
        return {}
      }
      if (op==="resetPermissions") {
        for (const p of permissions) SitePermissions.removeFromPrincipal(b.contentPrincipal,p.id,b)
        return identity({op:"identity",value})
      }
      const data = {host:b.currentURI.asciiHostPort, secure, document:state.document,
        canProtect, protection:canProtect && !exceptions.includes(b),
        permissions: permissions.map(p=>cleanLabel(p.id.split("^")[0])+" · "+
          (p.state === SitePermissions.ALLOW ? "Allowed" : "Blocked")).slice(0,10)}
      if (secure) {
        const info = b.securityUI.secInfo, cert = info.serverCert
        const date = stamp=>new Date(stamp/1000).toISOString().slice(0,10)
        data.subject = cleanLabel(cert.commonName || cert.displayName || data.host)
        data.issuer = cleanLabel(cert.issuerOrganization || cert.issuerCommonName || cert.issuerName || "")
        data.validity = date(cert.validity.notBefore)+" – "+date(cert.validity.notAfter)
        data.cipher = info.cipherName || ""
        data.protocol = ["SSL 3","TLS 1.0","TLS 1.1","TLS 1.2","TLS 1.3"][info.protocolVersion] || "TLS"
        data.fingerprint = cert.sha256Fingerprint || ""
      }
      return {identity:data,...await settings({op:"settings"})}
    }

    function sizeViewport({value,width,height}) {
      const b = current()
      if (value !== NavigableManager.getIdForBrowser(b)) return {error:"changed"}
      // Keep the real content area large enough for pointer events. The
      // outer window needs room for hidden chrome even in a private tab.
      const w = activeWindow()
      const outerWidth = Math.max(1024,width+64)
      const outerHeight = Math.max(1152,height+192)
      if (w.outerWidth !== outerWidth || w.outerHeight !== outerHeight)
        w.resizeTo(outerWidth,outerHeight)
      b.style.width = width + "px"
      b.style.height = height + "px"
      b.ownerDocument.synchronouslyUpdateRemoteBrowserDimensions(true)
      return {zoom:Math.round(100*(b.fullZoom || 1))}
    }

    async function setZoom({delta}) {
      const b=current(), w=activeWindow()
      if (delta < 30 || delta > 300) return {error:"unknown"}
      if (delta===100) await w.FullZoom.reset(b)
      else w.FullZoom.setZoom(delta/100,b)
      return {zoom:Math.round(100*b.fullZoom)}
    }

    let finding = null
    async function findText({op, value, delta, fields = {}}) {
      const b = current(), term = value || ""
      if (op === "endFind" || !term || finding?.browser !== b) {
        if (finding) {
          try {
            finding.finder.highlight(false, "", false)
            finding.finder.removeSelection(false)
            finding.finder.onFindbarClose()
          } catch {} // The previous tab may have closed.
          finding = null
        }
        if (op==="endFind" || !term) return {matches:{current:0,total:0}}
      }
      const finder = b.finder, win = activeWindow()
      const repeat = !!delta && finding?.term === term
      if (!finding) finder.onFindbarOpen()
      finding = {browser:b,finder,term}
      finder.caseSensitive = !!fields.match
      finder.entireWord = !!fields.words
      finder.matchDiacritics = !!fields.accents
      finder.onHighlightAllChange(!!fields.highlight)
      return new Promise(resolve=>{
        let wrapped = false
        const listener = {
          onFindResult(result) {
            wrapped = result.result === I.nsITypeAheadFind.FIND_WRAPPED
            if (result.result === I.nsITypeAheadFind.FIND_NOTFOUND) finish({current:0,total:0})
          },
          onMatchesCountResult(result) {
            if (result.searchString === term) finish(result)
          },
        }
        const timeout = win.setTimeout(()=>finish(null),3500)
        function finish(result) {
          win.clearTimeout(timeout)
          finder.removeResultListener(listener)
          if (!result || current()!==b) {resolve({error:"find"}); return}
          const {current:index,total,limit} = result
          resolve({matches:{current:index,total,limit,wrapped}})
        }
        finder.addResultListener(listener)
        if (repeat) finder.findAgain(term,delta<0,false,false)
        else finder.fastFind(term,false,false)
      })
    }
