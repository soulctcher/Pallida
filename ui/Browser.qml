// SPDX-License-Identifier: MPL-2.0
import QtQuick

Rectangle {
    id: root
    signal close()
    signal request(var cmd)
    color: "#f8f8f5"
    focus: true
    readonly property real u: Math.max(.55, Math.min(2.25, width / 720, height / 440))
    readonly property real bar: Math.round(58 * u)
    readonly property string starting: "Starting Pallida…"
    property string status: starting
    readonly property string loadingText: "Loading page…"
    readonly property bool loading: status === loadingText
    readonly property bool pageBusy: loading || openingLink.running
    readonly property string navigationText: openingLink.running && !loading ? "Opening link…" : status || site
    property int readerPage: 0
    // A site may handle a link itself or cancel it. Acknowledging the click
    // must not enable Stop or keep the toolbar busy indefinitely.
    Timer {
        id: openingLink
        interval: 5500
        property bool contentChanged: false
        property int fromPage: -1
        readonly property bool waitingForPicture: running && fromPage>=0
        function begin(picture) {
            fromPage=picture
            contentChanged=false
            restart()
        }
    }
    onLoadingChanged: if (loading && !openingLink.waitingForPicture) openingLink.stop()
    property bool awaitingNavigation: false
    property bool stopOnStart: false
    // Give the toolbar a paint before asking the browser to navigate.
    Timer {
        id: navigationStart
        interval: 26
        property var command
        onTriggered: root.request(command)
    }
    function submit(cmd) {
        if (["go","visit","search","home","back","forward","reload","openBookmark",
             "openHistory","openSuggestion","viewDownload","tracking"].includes(cmd.op) ||
            (cmd.op==="target" && ["new","private","duplicate","open"].includes(cmd.value))) {
            hideFind()
            openingLink.stop()
            security=""
            documentKey=""
            status=loadingText
            awaitingNavigation=true
            stopOnStart=false
            navigationStart.command=cmd
            navigationStart.restart()
        } else request(cmd)
    }
    function stopLoading() {
        if (!loading || fatal) return
        openingLink.stop()
        timings.note("Stop requested")
        if (navigationStart.running) {
            navigationStart.stop()
            awaitingNavigation=false
            status=""
            panels.busy=false
            request({op:"paint"})
        } else if (awaitingNavigation) {
            // The engine handles Stop out of band. Do not let it overtake a
            // navigation waiting behind a paint of the preceding page.
            stopOnStart=true
        } else request({op:"stop"})
    }
    property string site: "Pallida"
    property string address: ""
    property string problem: ""
    property bool fatal: false
    property bool canResume: false
    property bool newTabOnly: false
    property bool resumeFull: false
    property bool restoring: false
    function restartBrowser(blank) {
        if (!fatal) return
        restoring = !blank && canResume
        ready = false
        fatal = false
        problem = ""
        status = restoring ? "Reopening page…" : starting
        display.source = ""
        address = ""
        site = "Pallida"
        privateMode = false
        singlePage = false
        tabs = 1
        zoom = 100
        reading = restoring && resumeFull
        // Allow the toolbar and Full Screen to settle before sizing the engine.
        Qt.callLater(() => root.sizeRequest(blank ? "restartBlank" : "retry"))
    }
    function recoveryKey(event) {
        return fatal && ((!event.modifiers && [Qt.Key_Return,Qt.Key_Enter].includes(event.key)) ||
                         (event.modifiers===Qt.ControlModifier && [Qt.Key_R,Qt.Key_T].includes(event.key)))
    }
    property bool connected: false
    property bool ready: false
    readonly property alias diagnostics: timings
    readonly property bool menu: panels.mode === "menu"
    readonly property string panel: panels.mode
    property string star: ""
    property string security: ""
    property string documentKey: ""
    property bool finding: false
    readonly property string provider: options.search || "Google"
    readonly property var zoomLevels: [30,50,67,80,90,100,110,120,133,150,170,200,240,300]
    function changeZoom(direction) {
        let level=100
        if(direction>0)level=zoomLevels.find(n=>n>zoom) || 300
        if(direction<0)level=zoomLevels.slice().reverse().find(n=>n<zoom) || 30
        request({op:"zoom",delta:level})
    }
    function showFind() {
        panels.close()
        if(editingAddress) endEdit(false)
        finding=true
        finder.begin()
    }
    function hideFind() {
        if(!finding)return
        finding=false
        keyboardOpen=false
        finder.stop()
        forceActiveFocus()
    }
    function copyText(value) {
        clipboard.text=value
        clipboard.selectAll()
        clipboard.copy()
        clipboard.clear()
        notify("Copied to clipboard")
    }
    TextEdit {id:clipboard; visible:false; textFormat:TextEdit.PlainText}
    function preferences(section) {
        if (section==="developer" && !options.developer) section="general"
        hideFind()
        panels.section=section==="address"?"search":section || "general"
        panels.load("settings")
    }
    function showMenu() { panels.open("menu") }
    function notify(message) { problem = message; problemTimer.restart() }
    property bool reading: false
    property bool singlePage: false
    property bool fitPage: true
    property bool editingAddress: false
    property bool keyboardOpen: false
    // Some tablet input contexts keep their visible flag set after closing.
    // Use the actual keyboard rectangle, in window coordinates, to decide
    // which keyboard to show and keep the dialog above the occupied area.
    property rect keyboardRectangle: Qt.inputMethod.keyboardRectangle
    readonly property bool systemKeyboardOpen: keyboardRectangle.height > 0
    readonly property real keyboardInset: {
        if (!keyboardOpen) return 0
        if (!systemKeyboardOpen) return keys.height
        const top = mapFromItem(null, 0, keyboardRectangle.y).y
        const bottom = mapFromItem(null, 0, keyboardRectangle.y + keyboardRectangle.height).y
        const overlap = keyboardRectangle.y > 0 ? Math.max(0, height-top) : bottom-top
        return Math.min(height*.55, overlap)
    }
    readonly property bool fallbackKeyboardVisible: keyboardOpen && !systemKeyboardOpen && !waitForKeyboard.running
    // Give native TextInputs one turn to open the tablet's keyboard. Web
    // content has no native TextInput and can use Pallida keys immediately.
    Timer { id: waitForKeyboard; interval: 180 }
    onKeyboardOpenChanged: {
        if (keyboardOpen) {
            if (!systemKeyboardOpen && (editingAddress || panels.focusField || finding)) waitForKeyboard.restart()
        } else {
            waitForKeyboard.stop()
            if (systemKeyboardOpen && (input.activeFocus || panels.focusField?.activeFocus || finding)) Qt.inputMethod.hide()
        }
    }
    onSystemKeyboardOpenChanged: if (systemKeyboardOpen) waitForKeyboard.stop()
    property bool fieldFocused: false
    property bool tappedPage: false
    property bool penNear: false
    property bool proximityAvailable: false
    readonly property bool palmBlocked: penNear || grace.running || (!proximityAvailable && hover.hovered)
    function markContact() { grace.restart() }
    Timer { id: grace; interval: 300 }
    HoverHandler {
        id: hover
        acceptedDevices: PointerDevice.Stylus
        onHoveredChanged: if (!hovered && !root.proximityAvailable) root.markContact()
    }
    property int tabs: 1
    property int zoom: 100
    readonly property var jpegChoices: {
        const values = [0,50,75,93,100]
        const custom = options.customJPEG || options.jpegQuality
        if (custom > 0 && custom <= 100 && !values.includes(custom)) {
            values.push(custom)
            values.sort((a,b)=>a-b)
        }
        return values
    }
    readonly property var renderChoices: [0,33,50,75,100]
    readonly property int jpegQuality: options.jpegQuality || (zoom>100?100:93)
    readonly property bool fixedRender: !!options.renderPercent
    readonly property int renderPercent: fixedRender ? options.renderPercent : (reading?100:50)
    readonly property real density: Math.max(.8, Math.min(3.4, u))
    // Fixed sizes change the actual browser viewport. At 100% page zoom,
    // each CSS pixel gets one output pixel. Auto keeps a comfortable layout
    // when switching to a sharper full-screen frame.
    readonly property real layoutScale: fixedRender ? renderPercent / 100 : 1 / density
    function viewport(scale) {
        return Qt.size(Math.min(2160, Math.max(250, Math.round(page.width * scale))),
                       Math.min(2160, Math.max(100, Math.round(page.height * scale))))
    }
    readonly property size pageSize: viewport(layoutScale)
    readonly property int pageWidth: pageSize.width
    readonly property int pageHeight: pageSize.height
    readonly property real resolution: Math.min(Math.sqrt(3980000 / (pageWidth * pageHeight)),
                                               fixedRender ? 1 : Math.max(.5, density * renderPercent / 100))
    function showDisplayMenu() {
        if (!timings.showPercentages || panels.visible || panels.busy || !ready || fatal) return
        if (editingAddress) endEdit(false)
        panels.open("displayMenu")
    }

    readonly property string defaultLayout: "back,forward,reload,home,address,keyboard"
    property var options: ({home:"",layout:defaultLayout,bar:false,folder:""})
    property var scene: null
    property string sceneIssue: ""
    readonly property string partialNote:"Native QML drew a partial page."
    readonly property string redrawNote:"Redrawing page…"
    readonly property bool forceNative: !!options.developer && options.renderer==="native"
    readonly property bool nativeBlocked: forceNative && !scene && ready && !fatal &&
                                           site!=="New Tab" && site!=="Private Browsing"
    property var renderSample: null
    property int comparisonView: 1
    readonly property bool comparing: !!scene && options.renderer==="compare" && !!display.source.toString()
    readonly property bool canPrintScene: !!scene && !scene.partial && !!options.developer && !!options.renderer &&
                                           !privateMode && !pageBusy && !fatal && !editingAddress &&
                                           scene.parts.some(p=>p.kind==="text" && !!p.text) &&
                                           !scene.parts.some(p=>p.kind==="missing")
    function clearScene() {
        if (problem===partialNote || problem===redrawNote) problem=""
        scene=null
        sceneIssue=""
        renderSample=null
        comparisonView=1
    }
    function sampleCaption() {
        const s=renderSample
        if (!s || privateMode) return "Open a regular web page to take a sample."
        const name=s.mode==="native"?"Native QML":s.mode==="compare"?"Both engines":"Standard"
        const size=s.bytes<1024?s.bytes+" B":(s.bytes/1024).toFixed(1)+" KiB"
        return name+"  ·  "+s.capture+" ms  ·  "+size+(s.kib?"  ·  "+Math.round(s.kib/1024)+" MiB":"")
    }
    function sceneExplanation(reason) {
        return ({
            page:"This view has no available web layout.",
            private:"Private tabs don’t share page content with Native QML.",
            noText:"No supported text or images are visible.",
            interactive:"This page contains a protected form or editor.",
            effects:"Some visual effects are unsupported.",
            typography:"Some text styles are unsupported.",
            overlap:"Some text is covered.",
            clipping:"Some content is clipped.",
            images:"Some image regions are too large, too numerous or unavailable.",
            memory:"Pallida paused image capture to conserve memory.",
            load:"The site failed to load an image.",
            capture:"An image could not be captured.",
            layout:"Some elements could not be drawn.",
            pending:"An image is still loading.",
            complex:"This layout exceeds the experiment’s limits."
        }[reason]||"")
    }
    function sampleReason() {
        if (nativeBlocked) return sceneExplanation(sceneIssue)
        if (scene?.partial) {
            const counts={memory:0,capture:0,load:0,layout:0,decode:0}
            let images=0,lines=0
            for (const part of scene.parts) {
                if (part.kind==="missing") counts[part.reason]++
                if (part.kind==="image") images++
                if (part.kind==="text") lines++
            }
            const details=[]
            if (counts.memory) details.push(counts.memory+" skipped for memory")
            if (counts.load) details.push(counts.load+" failed to load")
            if (counts.capture) details.push(counts.capture+" failed to capture")
            if (counts.decode) details.push(counts.decode+" failed to display")
            if (counts.layout) details.push(counts.layout+" unsupported")
            if (!counts[scene.partial]) details.push(sceneExplanation(scene.partial))
            return "Partial QML · "+lines+(lines===1?" text run":" text runs")+" · "+images+
                   (images===1?" image region":" image regions")+"\n"+details.join(" · ")
        }
        if (scene?.simplifiedEffects) return "Some visual effects were simplified."
        if (forceNative || !renderSample?.reason) return ""
        return "Standard is showing this page. "+sceneExplanation(renderSample.reason)
    }
    function retryRegion(x,y) {
        if (!forceNative || !scene?.partial) return false
        const px=x*scene.w,py=y*scene.h
        for (let i=scene.parts.length-1;i>=0;i--) {
            const p=scene.parts[i]
            if (px<p.x || px>=p.x+p.w || py<p.y || py>=p.y+p.h) continue
            if (p.kind!=="missing") return false
            // Never send a blind click to a link underneath a missing tile.
            if (p.reason==="load") notify("The image failed to load. Reload the page to try again.")
            else if (p.reason==="layout") notify(sceneExplanation(p.reason))
            else {
                action("paint")
                notify(redrawNote)
            }
            return true
        }
        return false
    }
    property var favorites: []
    property var tabList: []
    property string activeTab: ""
    property bool privateMode: false
    property bool pendingAddress: false
    readonly property var labels: ({
        back:"Back",forward:"Forward",reload:"Reload",home:"Home",address:"Address",keyboard:"Keyboard",
        tabs:"Tabs",bookmarks:"Bookmarks",history:"History",downloads:"Downloads",print:"Save as PDF",
        private:"Private",new:"New tab",full:"Full Screen",settings:"Settings",space:"Flexible Space",divider:"Divider"
    })
    function tool(name) {
        switch(name) {
        case "keyboard":if (!nativeBlocked) keyboardOpen=!keyboardOpen;break
        case "new":action("newTab");break
        case "private":action("privateTab");break
        case "full":setReading(true);break
        case "tabs": case "print":panels.open(name);break
        case "settings":preferences();break
        case "bookmarks":case "downloads":case "history":panels.load(name);break
        default:action(name)
        }
    }
    function refreshBookmarks() {
        if(options.bar) request({op:"bar"})
    }

    function sizeRequest(op) {
        if (page.width > 0 && page.height > 0)
            request({op:op, w:pageWidth, h:pageHeight, scale:resolution, renderPercent:renderPercent,
                     value:keyboardOpen && !editingAddress && !finding && !panels.visible ? "input" : ""})
    }
    function action(op, value) {
        panels.close()
        if(["go","visit","search","home","newTab","privateTab","normalTab","closeTab","switchTab","nextTab","reload","back","forward","openBookmark","openHistory","openSuggestion"].includes(op)) {
            hideFind()
            security=""
            documentKey=""
        }
        pendingAddress = op==="newTab" || op==="privateTab" || op==="normalTab"
        if (pendingAddress || op==="closeTab" || op==="switchTab" || op==="nextTab") {
            clearScene()
            timings.finish()
            timings.reset()
            if (editingAddress) endEdit(false)
            input.text=""
            keyboardOpen=false
            display.source=""
        }
        problem = ""
        if (!fatal) submit({op:op, value:value || ""})
    }
    function receive(r) {
        touch.frame(r)
        if (r.status==="panBounds") {
            if (r.revision===pageInput.sequence && pageInput.trackingPan) pageInput.range=r.pan||null
            return
        }
        if (r.error || (r.status==="page" && panWait.running)) pageInput.clearDrag()
        if (typeof r.near === "boolean") {
            proximityAvailable = true
            if (penNear && !r.near) markContact()
            penNear = r.near
            return
        }
        connected = true
        if (r.status==="timingError") {
            timings.note("Could not save a timing")
            notify("Could not save the page timing.")
            return
        }
        if (r.status==="launch") timings.note("Browser starting")
        if (r.status==="navigationError") timings.note("Navigation failed")
        if (r.fatal) timings.note("Browser stopped")
        if (r.status==="suggest") { suggestions.receive(r); return }
        if (r.status==="opening") {
            if (!loading && !openingLink.waitingForPicture && !fatal && !editingAddress && !panels.visible)
                openingLink.begin(-1)
            return
        }
        if (r.status==="linkUpdated") {
            openingLink.contentChanged=true
            return
        }
        if (r.error) openingLink.stop()
        if (r.status==="find" || r.status==="endFind") { if(finding && r.matches) finder.results(r.matches); return }
        if (r.status==="zoom") {if(r.zoom)zoom=r.zoom; return}
        if (r.status==="copied") { panels.busy=false;panels.close();copyText(r.copy);return }
        if (r.status==="loading" || r.status==="progress") {
            timings.reset()
            security=""
            documentKey=""
            status=loadingText
            if (r.status==="progress") return
            if (navigationStart.running) return
            awaitingNavigation=false
            if (stopOnStart) {
                stopOnStart=false
                request({op:"stop"})
            }
        }
        if (r.options) {
            const toggle = r.status==="setDisplay" && !!options.developer!==!!r.options.developer
            if (r.options.renderer!==options.renderer || !r.options.developer) {
                if (options.renderer || r.options.renderer) {
                    clearScene()
                    display.source=""
                }
                timings.reset()
            }
            options = r.options
            if (toggle) {
                developerNotice.text=options.developer?"Developer mode enabled":"Developer mode disabled"
                developerTimeout.restart()
                timings.note("Developer mode enabled")
            }
            if (r.status==="setBar") refreshBookmarks()
            if (r.status==="setJPEGQuality" || r.status==="setRenderPercent") timings.result=null
            if (r.status==="options") {
                panels.importUnavailable = !!r.importUnavailable
                return
            }
        }
        if (r.status==="bar") { favorites=r.list?.items||[]; return }
        if (["bookmark","removeBookmark","editBookmark","addBookmark","addFolder","editFolder","removeFolder","moveBookmark"].includes(r.status)) refreshBookmarks()
        if (r.status==="page") {
            if (activeTab!==(r.active||"") || documentKey!==(r.document||"")) timings.reset()
            if (editingAddress && (activeTab!==(r.active||"") || privateMode!==!!r.private)) endEdit(false)
            // An unchanged frame or a route change alone can arrive while
            // the old content is still visible. Wait for the content paint.
            if (openingLink.running) {
                const changed=openingLink.waitingForPicture ?
                    r.sceneIssue || r.scene?.partial==="load" ||
                        ((r.scene || r.image) && r.readerPage && r.readerPage!==openingLink.fromPage) :
                    openingLink.contentChanged || r.loading
                if (changed || r.editing || activeTab!==(r.active||"") ||
                        (documentKey && documentKey!==(r.document||""))) openingLink.stop()
            }
            readerPage=r.readerPage||0
            if (documentKey && documentKey!==r.document) hideFind()
            documentKey=r.document||""
            security=r.security||""
            zoom=r.zoom || 100
            tabList = r.tabList || []
            activeTab = r.active || ""
            if (privateMode !== !!r.private) panels.pendingDownloads=[]
            privateMode = !!r.private
            if (!ready) refreshBookmarks()
        }
        if (r.error) {
            if (awaitingNavigation || r.fatal || r.status==="navigationError") {
                awaitingNavigation=false
                navigationStart.stop()
                stopOnStart=false
                status=""
            }
            pendingAddress=false
            if(finding) finder.results(null)
        }
        if (r.status === "page" || r.status === "bookmark" || r.list)
            star = r.star || ""
        if (panels.receive(r)) return
        if (r.error) {
            fatal = !!r.fatal
            if (fatal) {
                clearScene()
                canResume = !!r.canResume
                newTabOnly = r.status === "newTabOnly"
                resumeFull = reading
                restoring = false
                ready = false
                reading = false
                openingLink.stop()
                problemTimer.stop()
                developerTimeout.stop()
                if (editingAddress) endEdit(false)
                hideFind()
                suggestions.reset()
                input.text=""
                tappedPage=false
                fieldFocused=false
                keyboardOpen = false
                panels.pendingDownloads=[]
                panels.close()
                timings.reset()
                timings.lastSerial=0
                tabList=[]
                activeTab=""
                documentKey=""
                security=""
                star=""
                if (privateMode) {
                    display.source=""
                    address=""
                    site="Private Browsing"
                }
                forceActiveFocus()
            }
            problem = r.error
            if (!loading) status = ""
            if (!fatal) problemTimer.restart()
            return
        }
        if (r.status === "launch" && !restoring) status = starting

        if (r.status !== "page") return
        if (!ready || problem===redrawNote || (problem===partialNote &&
            (r.sceneIssue || (r.scene && !r.scene.partial)))) problem = ""
        site = r.site || "Pallida"
        address = r.address || ""
        tabs = r.tabs || 1
        singlePage = !!r.reader
        if (!ready) timings.note("First browser frame received")
        if (forceNative && r.sceneIssue) {
            scene=null
            display.source=""
            renderSample=privateMode?null:r.sample||(sceneIssue===r.sceneIssue?renderSample:null)
            sceneIssue=r.sceneIssue
            if (!editingAddress && !panels.visible && !finding) keyboardOpen=false
        } else if (r.scene || (r.image && !forceNative)) {
            const firstPartial=!!r.scene?.partial && !scene?.partial
            sceneIssue=""
            scene = !privateMode && options.developer && options.renderer && r.scene ? r.scene : null
            display.source = forceNative ? "" : r.image || ""
            renderSample = !privateMode && options.developer ? r.sample || null : null
            if (firstPartial && !options.statusBar && !panels.visible) notify(partialNote)
        } else if (privateMode) clearScene()
        restoring = false
        ready = true
        status = awaitingNavigation || r.loading ? loadingText : ""
        timings.page(r)
        if (!nativeBlocked && !panels.visible && !editingAddress && !finding && (tappedPage || fieldFocused !== !!r.editing)) {
            if (r.editing && tappedPage) keyboardOpen = true
            else if (!r.editing) keyboardOpen = false
        }
        if (pendingAddress && !panels.visible && !r.address) {
            pendingAddress=false
            if (!reading) edit()
        }
        tappedPage = false
        fieldFocused = !!r.editing
    }
    function edit(hardware) {
        openingLink.stop()
        panels.close()
        suggestions.reset()
        keys.shifted=false
        keys.symbols=false
        editingAddress = true
        hideFind()
        input.text = address || ""
        keyboardOpen = !hardware
        input.forceActiveFocus()
        input.selectAll()
    }
    function endEdit(openPage) {
        if (openPage && !input.text.trim()) return
        const value = input.text.trim()
        suggestions.reset()
        editingAddress = false
        keyboardOpen = false
        root.forceActiveFocus()
        if (openPage) {
            const route=/^about:preferences(?:#(general|search|address|downloads|privacy|home|appearance|passwords|developer))?$/i.exec(value)
            if(route) preferences((route[1]||"general").toLowerCase())
            else if (/^about:(timings|events)$/i.test(value)) {
                if (options.developer) panels.openLog(value.toLowerCase().slice(6))
                else notify("Page unavailable.")
            }
            else action("visit",value)
        }
    }
    function key(value) {
        if (panels.visible) { panels.key(value); return }
        if (finding) {finder.key(value);return}
        if (!editingAddress) {
            if (!nativeBlocked) action("key", value)
            else if (sceneIssue && !loading) nativeNotice.handle(value)
            return
        }
        if (value === "Enter") { suggestions.accept(); return }
        if (value === "Esc") { suggestions.cancelCompletion(); return }
        if (value === "Tab") { suggestions.move(1); return }
        if (input.selectionStart !== input.selectionEnd)
            input.remove(input.selectionStart, input.selectionEnd)
        else if (value === "Backspace" && input.cursorPosition > 0)
            input.remove(input.cursorPosition-1, input.cursorPosition)
        if (value !== "Backspace") input.insert(input.cursorPosition, value)
        if (suggestions.typed!==input.text) suggestions.changed()
    }
    function setReading(value) {
        timings.finish()
        panels.close()
        keyboardOpen = false
        reading = value
        if (value) {
            problem = "Hold the page and lift to exit full screen."
            problemTimer.restart()
        } else problem = ""
    }
    onPageWidthChanged: resize.restart()
    onPageHeightChanged: resize.restart()
    onResolutionChanged: resize.restart()
    Component.onCompleted: forceActiveFocus()
    function menuShortcut(event) {
        return event.key === Qt.Key_M && event.modifiers === Qt.ControlModifier &&
               ready && !fatal && !editingAddress && !finding && (!panels.visible || panels.dropdown)
    }
    function pageNavigation(event) {
        if (!ready || fatal || panels.visible || editingAddress || finding) return false
        const mods=event.modifiers & ~Qt.KeypadModifier
        const k=event.key
        if (mods===Qt.AltModifier) return [Qt.Key_Left,Qt.Key_Right,Qt.Key_Home].includes(k)
        if (mods===Qt.ControlModifier) return k===Qt.Key_L || (comparing && k>=Qt.Key_1 && k<=Qt.Key_5)
        return (!mods || mods===Qt.ShiftModifier) &&
            [Qt.Key_Tab,Qt.Key_Backtab,Qt.Key_Return,Qt.Key_Enter,Qt.Key_Space,
             Qt.Key_Left,Qt.Key_Right,Qt.Key_Up,Qt.Key_Down,Qt.Key_Home,Qt.Key_End,
             Qt.Key_PageUp,Qt.Key_PageDown].includes(k)
    }
    // The host window can dispatch shortcuts before ordinary key presses.
    // Claim only the keys handled by this focused browser.
    Keys.onShortcutOverride: event => {
        if (recoveryKey(event) || (panels.visible && panels.navigationKey(event)) || menuShortcut(event) || pageNavigation(event) ||
            (editingAddress && suggestions.handles(event)) ||
            (event.key === Qt.Key_Escape && (panels.visible || loading || (ready && !fatal))))
            event.accepted = true
    }
    Keys.onPressed: event => {
        if (fatal) {
            if (recoveryKey(event)) {
                event.accepted = true
                if (!event.isAutoRepeat) restartBrowser(newTabOnly || event.key===Qt.Key_T)
            }
            return
        }
        if (menuShortcut(event)) {
            event.accepted = true
            if (event.isAutoRepeat || panels.busy) return
            if (panels.visible) panels.close()
            else {
                showMenu()
                panels.firstChoice()
            }
            return
        }
        if ((event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab) && (event.modifiers & Qt.ControlModifier)) return
        if (panels.visible) {
            event.accepted = true
            if (event.key === Qt.Key_Escape) {
                if (!event.isAutoRepeat) panels.dismissPanel()
            } else if (panels.navigationKey(event)) panels.navigate(event)
            return
        }
        if (loading && !editingAddress && !finding && event.key===Qt.Key_Escape) {
            stopLoading()
            event.accepted=true
            return
        }
        if (!ready || editingAddress) return
        const ctrl=!!(event.modifiers & Qt.ControlModifier)
        if (comparing && !finding && event.modifiers===Qt.ControlModifier && event.key>=Qt.Key_1 && event.key<=Qt.Key_5)
            comparisonView=event.key-Qt.Key_1
        else if ((event.modifiers & Qt.AltModifier) && pageNavigation(event)) {
            if (!event.isAutoRepeat) action(event.key===Qt.Key_Home?"home":event.key===Qt.Key_Left?"back":"forward")
        }
        else if (event.key===Qt.Key_F5 || (ctrl && event.key===Qt.Key_R)) action("reload")
        else if (ctrl && event.key===Qt.Key_F) showFind()
        else if (event.key===Qt.Key_F3 || (ctrl && event.key===Qt.Key_G)) {
            if(!finding)showFind()
            else finder.run((event.modifiers&Qt.ShiftModifier)?-1:1)
        }
        else if (finding && event.key===Qt.Key_Escape) hideFind()
        else if (ctrl && [Qt.Key_Plus,Qt.Key_Equal,Qt.Key_Minus,Qt.Key_0].includes(event.key))
            changeZoom(event.key===Qt.Key_0?0:event.key===Qt.Key_Minus?-1:1)
        else if (ctrl && event.key===Qt.Key_B && !(event.modifiers&Qt.ShiftModifier)) panels.shortcut("bookmarks")
        else if (ctrl && event.key===Qt.Key_O && (event.modifiers&Qt.ShiftModifier)) panels.shortcut("bookmarks")
        else if (ctrl && event.key===Qt.Key_T) action("newTab")
        else if (ctrl && event.key===Qt.Key_W) {if(tabs>1)action("closeTab");else close()}
        else if (ctrl && event.key===Qt.Key_P && (event.modifiers & Qt.ShiftModifier)) action("privateTab")
        else if (ctrl && event.key===Qt.Key_P) panels.shortcut("print")
        else if (ctrl && event.key===Qt.Key_H) panels.shortcut("history")
        else if (ctrl && event.key===Qt.Key_J) panels.shortcut("downloads")
        else if (ctrl && event.key===Qt.Key_B && (event.modifiers & Qt.ShiftModifier)) panels.load("setBar",options.bar?"off":"on")
        else if (event.key === Qt.Key_F11) setReading(!reading)
        else if (ctrl && event.key === Qt.Key_D) panels.shortcut("bookmark")
        else if (ctrl && event.key === Qt.Key_L) {
            if (reading) setReading(false)
            edit(true)
        }
        else if (event.key === Qt.Key_Escape) {
            if (reading) setReading(false)
            else if (keyboardOpen) keyboardOpen = false
            else key("Esc")
        } else {
            if (ctrl || (event.modifiers & (Qt.AltModifier | Qt.MetaModifier)) || finding) return
            let k = ""
            switch(event.key) {
            case Qt.Key_Backspace: k="Backspace"; break
            case Qt.Key_Return: case Qt.Key_Enter: k="Enter"; break
            case Qt.Key_Tab: k="Tab"; break
            case Qt.Key_Backtab: k="Shift+Tab"; break
            case Qt.Key_Space: k=(event.modifiers & Qt.ShiftModifier)?"Shift+Space":" "; break
            case Qt.Key_Home: k="Home"; break
            case Qt.Key_End: k="End"; break
            case Qt.Key_Left: k="Left"; break
            case Qt.Key_Right: k="Right"; break
            case Qt.Key_Up: k="Up"; break
            case Qt.Key_Down: k="Down"; break
            case Qt.Key_PageUp: k="PageUp"; break
            case Qt.Key_PageDown: k="PageDown"; break
            case Qt.Key_Delete: k="Delete"; break
            default: if (event.text.length === 1) k=event.text
            }
            if (!k) return
            if ((event.modifiers & Qt.ShiftModifier) && ["Tab","Left","Right","Up","Down","Home","End"].includes(k))
                k="Shift+"+k
            key(k)
        }
        event.accepted = true
    }
    Timer {
        running: !root.connected && !root.fatal
        repeat: true
        interval: 500
        triggeredOnStart: true
        onTriggered: root.sizeRequest("start")
    }
    Timer {
        running: !root.ready && !root.fatal
        interval: 65000
        onTriggered: root.problem = "Startup is taking longer than expected."
    }
    Timer {
        id: resize
        interval: 240
        onTriggered: if (root.connected && !root.fatal) root.sizeRequest("size")
    }
    Timer { id: problemTimer; interval: 4600; onTriggered: if (!root.fatal) root.problem = "" }

    component Tool: ControlKey { unit: root.u; guard: root }
    Rectangle {
        id: toolbar
        width: root.width
        height: root.reading ? 0 : navigation.barHeight
        color: root.color
        visible: !root.reading
        enabled: !panels.visible
        Navigation { id:navigation; width:parent.width; height:parent.height; shell:root; panes:panels }
        Row {
            id:addressEdit
            visible: root.editingAddress
            anchors.horizontalCenter:parent.horizontalCenter
            y:navigation.strip+5*root.u
            spacing: 8 * root.u
            Tool { visible:root.privateMode; title:"Private Browsing"; icon:"private"; selected:true; color:"#5b3288"; enabled:false; opacity:1 }
            Tool { label: "Cancel"; width: 80 * root.u; onTapped: root.endEdit(false) }
            Rectangle {
                id:addressBox
                width: root.width - (root.privateMode?238:180) * root.u
                height: 47 * root.u
                radius: 6 * root.u
                border.width: 1.5 * root.u
                border.color: "#191919"
                Text {
                    visible: !input.text || !!suggestions.preview
                    anchors.left:parent.left; anchors.leftMargin:10*root.u; anchors.verticalCenter:parent.verticalCenter
                    width:parent.width-20*root.u; elide:Text.ElideRight
                    text:suggestions.preview || (suggestions.search?"Search with "+root.provider+" or enter address":"Enter an HTTPS address")
                    textFormat:Text.PlainText
                    font.family:"Noto Sans";font.pixelSize:(suggestions.preview?19:17)*root.u;color:suggestions.preview?"#191919":"#595959"
                }
                TextInput {
                    id: input
                    objectName:"addressInput"
                    opacity:suggestions.preview?0:1
                    anchors.fill: parent
                    anchors.margins: 7 * root.u
                    maximumLength: 2048
                    inputMethodHints: Qt.ImhNoAutoUppercase | Qt.ImhPreferLowercase | Qt.ImhNoPredictiveText
                    selectionColor:"#272724"
                    selectedTextColor:"white"
                    font.family: "Noto Sans"
                    font.pixelSize: 19 * root.u
                    clip: true
                    verticalAlignment: TextInput.AlignVCenter
                    selectByMouse: false
                    PenInput {
                        anchors.fill: parent
                        guard: root
                        onGesture: start => {
                            suggestions.current=-1
                            input.cursorPosition = input.positionAt(start.x, start.y)
                            root.keyboardOpen=true
                        }
                    }
                    onTextEdited: suggestions.changed()
                    Keys.onPressed: event => suggestions.press(event)
                    onAccepted: suggestions.accept()
                }
            }
            Tool { label: "Go"; selected: true; width: 60*root.u; onTapped: suggestions.accept() }
        }
        Rectangle { width: parent.width; height: Math.max(1,root.u); anchors.bottom: parent.bottom; color: "#555555" }
    }
    Item {
        id: page
        anchors.top: toolbar.bottom
        anchors.bottom: finder.top
        width: root.width
        clip: true
        Loader {
            id:sceneLayer
            active:!!root.scene
            visible:!root.comparing || root.comparisonView!==0
            anchors.fill:parent
            transform:[
                Scale {origin.x:touch.pivot.x;origin.y:touch.pivot.y;xScale:touch.factor;yScale:touch.factor},
                Translate {x:pageInput.offset}
            ]
            sourceComponent:NativePage {
                scene:root.scene
                outlines:root.comparing && root.comparisonView===4
                onDecodeFailed:failed=>{
                    if (!root.forceNative || !root.scene) return
                    const parts=root.scene.parts.map(p=>p.kind==="image" && failed.includes(p.source) ?
                        {kind:"missing",reason:"decode",x:p.x,y:p.y,w:p.w,h:p.h} : p)
                    root.scene=Object.assign({},root.scene,{parts:parts,partial:"decode"})
                }
            }
        }
        Image {
            id: display
            objectName:"standardFrame"
            opacity:!root.scene || (root.comparing && root.comparisonView===0) ? 1 :
                    root.comparing && root.comparisonView===2 ? .5 : 0
            anchors.fill: parent
            transform: [
                Scale {
                    origin.x:touch.pivot.x;origin.y:touch.pivot.y
                    xScale:touch.factor;yScale:touch.factor
                },
                Translate {x:pageInput.offset}
            ]
            cache: false
            smooth: true
            onStatusChanged: if (status === Image.Ready) timings.imageReady()
            else if (status === Image.Error) {
                timings.reset()
                timings.note("Page image unavailable")
                root.problem = "Page image unavailable. Choose Redraw in the menu."
                problemTimer.restart()
            }
        }
        Loader {
            anchors.fill:parent
            active:root.comparing && root.comparisonView===3
            sourceComponent:SceneDifference {
                page:sceneLayer.item
                reference:display
                frame:display.source.toString()
            }
        }
        Column {
            visible:root.privateMode && root.site==="Private Browsing" && !root.status && !root.fatal
            anchors.centerIn:parent; width:Math.min(parent.width-60*root.u,500*root.u)
            spacing:16*root.u
            Tool { icon:"private";title:"Private Browsing";selected:true;color:"#5b3288";anchors.horizontalCenter:parent.horizontalCenter;onTapped:panels.open("privateInfo") }
            Text { text:"Private Browsing";font.family:"Noto Sans";font.pixelSize:26*root.u;font.weight:Font.DemiBold;anchors.horizontalCenter:parent.horizontalCenter }
            Text {
                width:parent.width;horizontalAlignment:Text.AlignHCenter;wrapMode:Text.Wrap
                text:"Close all private tabs to clear private cookies and site data. Saved files and bookmarks stay on this tablet."
                font.family:"Noto Sans";font.pixelSize:17*root.u
            }
        }
        Column {
            visible: !root.fatal && (!root.ready || (root.site === "New Tab" && !root.status && !root.editingAddress))
            anchors.centerIn: parent
            spacing: 15 * root.u
            Image {
                anchors.horizontalCenter: parent.horizontalCenter
                source: "fox.svg"
                sourceSize.width: 94 * root.u
                sourceSize.height: 94 * root.u
            }
            Text { anchors.horizontalCenter: parent.horizontalCenter; text:"Pallida"; font.family:"Noto Sans"; font.pixelSize:32*root.u; font.bold:true }
            Text { visible:root.restoring; anchors.horizontalCenter:parent.horizontalCenter; text:"Reopening page…"; font.family:"Noto Sans"; font.pixelSize:18*root.u }
            Text { visible:root.ready; anchors.horizontalCenter:parent.horizontalCenter; text:"Tap the address bar to search or open a page."; font.family:"Noto Sans"; font.pixelSize:18*root.u }
        }
        PenInput {
            id:pageInput
            objectName:"pageSurface"
            property int sequence:0
            property bool trackingPan:false
            property point origin
            property real drag:0
            property var range:null
            readonly property real offset:range?.root?Math.max(-range.right*width,Math.min(range.left*width,drag)):0
            function clearDrag() {
                panWait.stop()
                trackingPan=false
                range=null
                drag=0
            }
            // Query the touched element once. Move the visible snapshot
            // locally until Gecko delivers the new content on release.
            onDragStarted:position=>{clearDrag();origin=position;sequence++}
            onTracking:position=>{
                const dx=position.x-origin.x,dy=position.y-origin.y
                if (!trackingPan && Math.abs(dx)>14*root.u && Math.abs(dx)>Math.abs(dy) && !root.editingAddress) {
                    trackingPan=true
                    root.request({op:"panBounds",serial:sequence,x:origin.x/width,y:origin.y/height})
                }
                if (trackingPan) drag=Math.abs(dx)>Math.abs(dy)?dx:0
            }
            onCancelled:clearDrag()
            Timer {id:panWait;interval:3000;onTriggered:pageInput.clearDrag()}
            anchors.fill: parent
            guard: root
            enabled: root.ready && !root.fatal && !root.nativeBlocked && !panels.visible
            acceptTouch:false
            allowDrag: true
            holdMenu: !root.reading && !root.editingAddress
            onGesture: (start, end, heldDown) => {
                if (root.editingAddress) { clearDrag();root.endEdit(false); return }
                openingLink.stop()
                root.forceActiveFocus()
                const dx = end.x - start.x, dy = end.y - start.y
                trackingPan=false
                if (Math.abs(dx)>Math.abs(dy) && Math.abs(dx)>=14*root.u) {
                    drag=dx
                    if (offset) panWait.restart()
                    else clearDrag()
                    root.request({op:"pan",x:start.x/width,y:start.y/height,dx:-dx/width})
                    return
                }
                clearDrag()
                if (Math.max(Math.abs(dx), Math.abs(dy)) < 14 * root.u) {
                    if (heldDown && root.reading) { root.setReading(false); return }
                    if (root.retryRegion(start.x/width,start.y/height)) return
                    if (heldDown) {
                        panels.contextAt(start.x/width,start.y/height)
                        return
                    }
                    root.tappedPage = true
                    // The site owns the tap. Acknowledge it before waiting
                    // for its click handler or a new network request.
                    if (root.singlePage && (start.x<width/3 || start.x>width*2/3) &&
                            start.y>44*root.u && start.y<height-44*root.u)
                        openingLink.begin(root.readerPage)
                    root.request({op:"tap",x:start.x/width,y:start.y/height})
                } else root.request({op:"scroll",x:start.x/width,y:start.y/height,
                                   delta:Math.round(-dy/height*root.pageHeight*1.5)})
            }
            WheelHandler {
                target: null
                enabled: !root.palmBlocked && !panels.visible
                onWheel: wheel => root.request({op:"scroll",x:wheel.x/page.width,y:wheel.y/page.height,delta:-wheel.angleDelta.y})
            }
        }
        PageTouch {
            id:touch
            anchors.fill:parent
            enabled:pageInput.enabled
            shell:root
            surface:pageInput
        }
        Column {
            id:nativeNotice
            objectName:"nativeNotice"
            visible:root.nativeBlocked && !!root.sceneIssue && !root.editingAddress
            anchors.centerIn:parent
            width:Math.min(parent.width-36*root.u,455*root.u)
            spacing:13*root.u
            property bool standardSelected:false
            onVisibleChanged:standardSelected=false
            function handle(key) {
                if (key==="Right" || key==="Left" || key==="Tab" || key==="Shift+Tab")
                    standardSelected=!standardSelected
                else if (key==="Enter" || key===" ") {
                    if (standardSelected) useStandard.tapped()
                    else retryNative.tapped()
                }
            }
            Text {
                width:parent.width
                horizontalAlignment:Text.AlignHCenter
                text:root.loading?"Loading page…":"Native QML unavailable"
                font.family:"Noto Sans";font.weight:Font.DemiBold;font.pixelSize:23*root.u
            }
            Text {
                visible:!root.loading
                width:parent.width
                horizontalAlignment:Text.AlignHCenter
                text:root.sceneExplanation(root.sceneIssue)
                font.family:"Noto Sans";font.pixelSize:17*root.u
                wrapMode:Text.WordWrap
            }
            Row {
                visible:!root.loading
                anchors.horizontalCenter:parent.horizontalCenter
                spacing:12*root.u
                Tool {
                    id:retryNative
                    label:"Retry";framed:true;width:108*root.u
                    selected:!nativeNotice.standardSelected
                    onTapped:root.action("paint")
                }
                Tool {
                    id:useStandard
                    label:"Use Standard";framed:true;width:150*root.u
                    selected:nativeNotice.standardSelected
                    onTapped:root.request({op:"setRenderer",value:"standard"})
                }
            }
            Tool {
                visible:root.reading
                anchors.horizontalCenter:parent.horizontalCenter
                label:"Exit Full Screen";framed:true;width:170*root.u
                onTapped:root.setReading(false)
            }
        }
        Rectangle {
            objectName:"compareStrip"
            visible:root.comparing && !root.keyboardOpen && !root.reading
            anchors.bottom:parent.bottom
            width:parent.width
            readonly property real unit:Math.min(root.u,width/570)
            height:54*unit
            color:"#f8f8f5"
            Rectangle {width:parent.width;height:Math.max(1,parent.unit);color:"#565650"}
            Row {
                anchors.centerIn:parent
                Repeater {
                    model:["Standard","Native","Overlay","Changes","Bounds"]
                    ControlKey {
                        required property string modelData
                        required property int index
                        guard:root;unit:parent.parent.unit
                        label:modelData;width:Math.min(130*unit,(page.width-8*unit)/5)
                        selected:root.comparisonView===index
                        onTapped:root.comparisonView=index
                    }
                }
            }
        }
        Rectangle {
            objectName:"pinchZoom"
            visible:touch.preview
            color:"#202020";radius:6*root.u
            anchors.horizontalCenter:parent.horizontalCenter
            anchors.top:parent.top;anchors.topMargin:14*root.u
            width:100*root.u;height:44*root.u
            Text {
                anchors.centerIn:parent;text:touch.targetZoom+"%"
                color:"white";font.family:"Noto Sans";font.pixelSize:20*root.u
            }
        }
        Rectangle {
            id: fullScreenLoad
            visible: root.reading && root.pageBusy && !panels.visible
            anchors.top:parent.top; anchors.topMargin:12*root.u
            anchors.horizontalCenter:parent.horizontalCenter
            width: 202*root.u
            height: 48*root.u
            radius: 6*root.u
            color: "#202020"
            border.color: "white"; border.width: Math.max(1,root.u)
            PenInput {
                anchors.fill:parent; guard:root
                onGesture: (s,e,held) => { if (held) root.setReading(false) }
            }
            Tool {
                icon:root.loading ? "stop" : "loading"
                title:root.loading ? "Stop" : "Opening link"
                width:44*root.u; height:parent.height-4*root.u
                anchors.verticalCenter:parent.verticalCenter
                anchors.left:parent.left; anchors.leftMargin:2*root.u
                selected:true; enabled:root.loading; opacity:1
                onTapped:root.stopLoading()
            }
            Text {
                x:46*root.u; width:parent.width-x-6*root.u
                anchors.verticalCenter:parent.verticalCenter
                text:root.navigationText; textFormat:Text.PlainText
                font.family:"Noto Sans"; font.pixelSize:17*root.u
                font.weight:Font.DemiBold; color:"white"
            }
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 12 * root.u
            visible: !!root.problem
            color: "#222222"
            width: Math.min(root.width-32*root.u, 520*root.u)
            height: notice.implicitHeight + (root.fatal ? 92 : 32)*root.u
            radius: 8*root.u
            Text {
                id: notice; anchors.horizontalCenter: parent.horizontalCenter; y:16*root.u
                width: parent.width - 32 * root.u
                color: "white"; font.family: "Noto Sans"; font.pixelSize: 18*root.u
                wrapMode: Text.WordWrap; text: root.problem; textFormat: Text.PlainText
                horizontalAlignment: Text.AlignHCenter
            }
            PenInput { anchors.fill: parent; guard: root; enabled: !root.fatal; onGesture: root.problem="" }
            Row {
                visible: root.fatal
                anchors.horizontalCenter: parent.horizontalCenter
                anchors.bottom: parent.bottom; anchors.bottomMargin: 14*root.u
                spacing: 14*root.u
                Tool {
                    label: "New Tab"; framed: true; width: 128*root.u
                    visible: root.canResume || root.newTabOnly
                    onTapped: root.restartBrowser(true)
                }
                Tool {
                    label: "Retry"; framed: true; width: 128*root.u
                    visible: !root.newTabOnly
                    onTapped: root.restartBrowser(false)
                }
            }
        }
    }
    AddressSuggestions {
        id:suggestions
        shell:root;input:input
        x:addressEdit.x+addressBox.x;y:addressEdit.y+addressBox.height+3*root.u
        width:addressBox.width
        available:keys.y-y-4*root.u
    }
    FindBar {
        id:finder; shell:root
        anchors.bottom:timings.top; width:root.width
        visible:root.finding; enabled:!panels.visible
    }
    TimingBar {
        id:timings; shell:root; pageImage:display
        anchors.bottom:keys.top; width:root.width
    }
    Panels {
        id: panels
        shell: root
        width: root.width
        height: keys.y
    }
    Keyboard {
        id: keys
        guard: root
        unit: root.u
        width: root.width
        visible: root.fallbackKeyboardVisible
        y: root.height - root.keyboardInset
        onTyped: value => root.key(value)
        onDismiss: if (root.editingAddress) root.endEdit(false); else root.keyboardOpen = false
    }
    Timer {id:developerTimeout;interval:2600}
    Rectangle {
        visible:developerTimeout.running
        anchors.horizontalCenter:parent.horizontalCenter
        anchors.bottom:keys.top
        anchors.bottomMargin:timings.height+14*root.u
        color:"#222220";radius:6*root.u
        width:developerNotice.implicitWidth+32*root.u;height:44*root.u
        Text {
            id:developerNotice
            anchors.centerIn:parent
            color:"white";font.family:"Noto Sans";font.pixelSize:17*root.u;font.weight:Font.Medium
        }
    }
}
