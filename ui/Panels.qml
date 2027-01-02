// SPDX-License-Identifier: MPL-2.0
import QtQuick

Item {
    id: panes
    required property var shell
    property string mode: ""
    property string section:"general"
    property var timingRows:[]
    property string logParent:""
    readonly property bool showingLog: mode==="timings" || mode==="events"
    function openLog(name) {
        if (!shell.options.developer || busy) return
        shell.diagnostics.finish()
        logParent=mode==="settings"?"settings":""
        if (name==="timings") load("timingLog")
        else if (name==="events") open("events")
    }
    function toggleDisplay(name) {
        load("setDisplay",shell.options[name]?"off":"on",0,{name:name})
    }
    property var identity:({})
    property string originMode:""
    property string qualityParent:"jpegQuality"
    property string rendererParent:"settings"
    readonly property string rendererName:shell.options.renderer==="native"?"Paper":"Compatibility"
    readonly property string clockName:shell.options.clock==="off"?"Off":shell.options.clock==="24h"?"24-hour":"12-hour (AM/PM)"
    property var context:({})
    property var pendingDownloads:[]
    property string chooseFrom:""
    property var folderChoices:({})
    property string folderID:""
    property string query:""
    property string ordering:""
    property bool removingMark:false
    function openSaved(item) {
        if(item.folder)showFolder(item.guid)
        else shell.action("openBookmark",item.guid)
    }
    function showFolder(id) {
        folderID=id||""
        query=""
        load("bookmarks")
    }
    function bookmarkFields(extra) {return Object.assign({folder:folderID,query:query,sort:ordering},extra||{})}
    function bookmarkActions(item){
        chosen=item
        originMode=mode
        open("markMenu")
    }
    function pageActions(){
        context=({})
        open("context")
    }
    function tabActions(item) {
        chosen=item
        originMode=mode
        open("tabMenu")
    }
    function contextAt(x,y) {
        if (busy) return
        busy=true
        shell.request({op:"context",value:shell.documentKey,x:x,y:y})
    }
    function target(kind,op,id) {load("target",op,0,{name:kind,address:id||""})}
    function destination(name,ask) {
        if(chooseFrom==="download"||chooseFrom==="prompt")
            load("moveDownload",chosen.key,0,{name:name})
        else load("saveDestination",settings.key,0,{name:name,ask:!!ask})
    }
    function promptDownload(){
        if(busy || shell.editingAddress || shell.finding || shell.reading || !pendingDownloads.length ||
           (visible && mode!=="downloads"))return
        chosen=pendingDownloads[0]
        pendingDownloads=pendingDownloads.slice(1)
        chooseFrom="prompt"
        open("destination")
    }
    Timer {interval:600;repeat: true;running:panes.pendingDownloads.length>0;onTriggered:panes.promptDownload()}
    readonly property bool dropdown: mode === "menu" || mode === "help" || mode === "more"
    readonly property bool contextActions: mode==="context" || mode==="markMenu" || mode==="historyMenu" || mode==="tabMenu"
    property Item menuFocus: null
    property bool keyboardMode: false
    property var returnPoints: []

    // Follow the live QML order, including delegates, without tabbing into
    // toolbar buttons behind the sheet or the decorative icons inside rows.
    function menuRows(includeHeader) {
        const rows = [], header = []
        function collect(item, row) {
            if (!item || !item.visible || !item.enabled) return
            if (typeof item.activateMenuItem === "function" || item instanceof TextInput) {
                if (!item.readOnly) {
                    if (row) row.push(item)
                    else rows.push([item])
                }
                return
            }
            if (item instanceof Row || item instanceof Grid || item.navigationRow || item.navigationHeader) {
                const group = []
                for (const child of item.children) collect(child, group)
                if (item.navigationHeader) header.push(...group)
                else if (item instanceof Grid) {
                    for (let i=0; i<group.length; i+=item.columns)
                        rows.push(group.slice(i, i+item.columns))
                } else if (group.length) rows.push(group)
                return
            }
            for (const child of item.children) collect(child, row)
        }
        collect(logLoader.item || preferencesLoader.item || customLoader.item || body.item)
        // Escape also reaches Back. Keep the first action first on entry.
        if (header.length && (!dropdown || includeHeader)) rows.push(header)
        return rows
    }
    function highlight(item, keepKeyboard) {
        if (!item) return
        keyboardMode = true
        if (!keepKeyboard || !(item instanceof TextInput)) shell.keyboardOpen = false
        menuFocus = item
        focusField = item instanceof TextInput ? item : null
        if (focusField) focusField.forceActiveFocus()
        else shell.forceActiveFocus()
    }
    // Loaders destroy their children on a change of panel. Remember the
    // position, never the item or its text. Drop child positions on return.
    function rememberChoice(row, col) {
        if (returnPoints.length && returnPoints[returnPoints.length-1].name === mode) returnPoints.pop()
        returnPoints.push({name:mode, row:row, col:col})
    }
    function firstChoice(from) {
        const rows = menuRows()
        if (!rows.length) return
        const depth = returnPoints.findIndex(p => p.name === mode)
        const point = depth >= 0 ? returnPoints.splice(depth)[0] : null
        const previous = from && rows.find(row => row[0].submenu === from)
        const category = rows.find(row => row[0].navCategory && row[0].selected)
        highlight(previous?.[0] || (point && rows[point.row]?.[point.col]) || category?.[0] || rows[0][0])
    }
    function shortcut(name) {
        keyboardMode = true
        if (name === "print") open(name)
        else if (name === "bookmark") bookmark()
        else load(name)
    }
    function navigationKey(event) {
        const mods = event.modifiers & ~Qt.KeypadModifier
        const k = event.key
        if (!mods && showingLog && (k===Qt.Key_PageUp || k===Qt.Key_PageDown)) return true
        if (mods === Qt.ShiftModifier)
            return [Qt.Key_Backtab, Qt.Key_Tab, Qt.Key_Return, Qt.Key_Enter].includes(k) ||
                (mode === "customize" && [Qt.Key_Left, Qt.Key_Right].includes(k))
        return !mods && [Qt.Key_Tab, Qt.Key_Backtab, Qt.Key_Up, Qt.Key_Down, Qt.Key_Left,
                         Qt.Key_Right, Qt.Key_Return, Qt.Key_Enter, Qt.Key_Space].includes(k)
    }
    function fieldKey(event) {
        if (!navigationKey(event)) return
        if ([Qt.Key_Up, Qt.Key_Down, Qt.Key_Tab, Qt.Key_Backtab].includes(event.key)) {
            event.accepted = true
            navigate(event)
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            event.accepted = true
            if (!busy && !event.isAutoRepeat && !(event.modifiers & Qt.ShiftModifier)) {
                highlight(focusField)
                key("Enter")
            }
        }
    }
    function navigate(event) {
        if (busy) return
        const k = event.key, shift = !!(event.modifiers & Qt.ShiftModifier)
        if (showingLog && (k===Qt.Key_PageUp || k===Qt.Key_PageDown)) {
            logLoader.item.turn(k===Qt.Key_PageUp?-1:1)
            return
        }
        const tabbing = k === Qt.Key_Tab || k === Qt.Key_Backtab
        const rows = menuRows(tabbing || menuFocus?.parent?.navigationHeader)
        if (!rows.length) return
        const current = focusField?.activeFocus ? focusField : menuFocus
        const index = rows.findIndex(row => row.includes(current))
        if (tabbing) {
            const all = [].concat(...rows)
            const i = all.indexOf(current)
            const reverse = shift || k === Qt.Key_Backtab
            const start = reverse ? all.length-1 : 0
            highlight(all[i < 0 ? start : (i + (reverse ? -1 : 1) + all.length) % all.length], event.onScreen)
            return
        }
        if (index < 0) {
            if (k === Qt.Key_Up) highlight(rows[rows.length-1][0])
            else if (k === Qt.Key_Left && dropdown && mode !== "menu") back()
            else firstChoice()
            return
        }
        const row = rows[index], col = row.indexOf(current)
        if (k === Qt.Key_Up || k === Qt.Key_Down) {
            const lane = mode === "settings" ? rows.filter(r => !!r[0].navCategory === !!current.navCategory) : rows
            const step = k === Qt.Key_Up ? -1 : 1
            const next = lane[(lane.indexOf(row) + step + lane.length) % lane.length]
            highlight(next === row ? row[(col+step+row.length)%row.length] : next[Math.min(col,next.length-1)])
        } else if (k === Qt.Key_Left || k === Qt.Key_Right) {
            const delta = k === Qt.Key_Left ? -1 : 1
            if (current instanceof TextInput) return
            if (shift && typeof current.moveTool === "function") current.moveTool(delta)
            else if (row[col+delta]) highlight(row[col+delta])
            else if (delta < 0 && ((dropdown && mode !== "menu") || ["jpegQuality","renderPercent","renderer","clock"].includes(mode))) back()
            else if (delta < 0 && mode === "settings" && !current.navCategory)
                highlight(rows.find(r => r[0].navCategory && r[0].selected)?.[0] || rows[0][0])
            else if (delta > 0 && (current.submenu || current.navCategory) && !event.isAutoRepeat) {
                rememberChoice(index, col)
                current.activateMenuItem()
            }
        } else if (!event.isAutoRepeat && typeof current.activateMenuItem === "function") {
            rememberChoice(index, col)
            if (shift && current.holdMenu) current.held()
            else if (!shift) current.activateMenuItem()
        }
    }

    // The ring remains distinct from the selected category and default button.
    Rectangle {
        parent: panes.menuFocus instanceof TextInput ? panes.menuFocus.parent : panes.menuFocus || panes
        visible: !!panes.menuFocus && !panes.dropdown && !panes.busy
        z: 10
        anchors.fill: parent
        radius: 6*panes.u
        color:"transparent"
        border.color:"#151515"
        border.width:Math.max(2, 3*panes.u)
        Rectangle {
            anchors.fill:parent;anchors.margins:parent.border.width
            radius:3*panes.u;color:"transparent";border.color:"white";border.width:Math.max(1,1.5*panes.u)
        }
    }
    PointHandler {
        onActiveChanged: if (active && (!panes.shell.palmBlocked || point.device.pointerType === PointerDevice.Pen)) {
            panes.menuFocus = null
            panes.keyboardMode = false
            panes.returnPoints = []
        }
    }
    readonly property real u: Math.min(shell.u, (height - (dropdown ? shell.bar : 0) - 10) /
                                         (dropdown ? 776 : mode==="bookmarks" ? 693 : mode==="editor" && edit.kind==="login" ? 455 : 620))
    readonly property real inner: sheet.width - 32*u
    readonly property string project: "https://github.com/soulctcher/Pallida"
    property string appVersion: ""
    readonly property string guideUrl: project+"/blob/"+(appVersion ? "v"+appVersion : "main")+"/docs/using-pallida.md"
    property var listing: ({items: [], page:0, total:0})
    property var logins: ({items: [], page:0, count:0})
    property var settings: ({})
    property var details: ({})
    property var offer: ({})
    property var edit: ({})
    property string alert: ""
    property string clearChoice: ""
    property bool busy: false
    property var focusField: null
    visible: mode !== ""

    property bool settingsPasswords:false
    property bool settingsAbout:false
    property string customizeParent:"settings"
    property string clearParent:"settings"
    property string folderParent:"settings"
    property var rows: ({items:[],page:0,total:0})
    property var chosen: ({})
    property int tabPage:0
    property bool printing:false
    property bool importUnavailable:false
    readonly property string folderLabel:shell.options.folder ? (shell.options.folderName || "Choose another folder") : "Pallida PDFs"
    property var linkDestination: ({})
    property bool fetchingPDF:false
    property string pdfProgress:""
    function cancelTransfer() {
        pdfPoll.stop()
        fetchingPDF=false
        shell.request({op:"cancelPDF"})
    }
    Timer {
        id:pdfPoll; interval:550
        onTriggered:if (panes.fetchingPDF) panes.shell.request({op:"pollPDF"})
    }

    function customize(parentPage) {
        customizeParent=parentPage
        open("customize")
    }
    function goBack() {
        switch(mode) {
        case "help":case "more":return "menu"
        case "about":return settingsAbout?"settings":"help"
        case "timings":case "events":return logParent
        case "certificate":case "permissions":case "tracking":return "identity"
        case "identity":return ""
        case "markMenu":case "tabMenu":return originMode
        case "historyMenu":return "history"
        case "sortBookmarks":case "filterBookmarks":return "bookmarks"
        case "pickFolder":return "editor"
        case "destination":return chooseFrom==="prompt"?"downloads":chooseFrom||"settings"
        case "newDestination":return "destination"
        case "jpegQuality":case "renderPercent":return "menu"
        case "customQuality":return qualityParent
        case "renderer":return rendererParent
        case "clock":return "settings"
        case "engines":case "home":case "cookies":case "clear":return "settings"
        case "confirmData":return clearParent==="history"?"history":clearParent==="identity"?"identity":"clear"
        case "passwords":return settingsPasswords?"settings":""
        case "customize":return customizeParent
        case "folders":return folderParent
        case "linkedPDF":return "context"
        case "removeHistory":return "history"
        case "download":case "newDownload":return "downloads"
        case "deleteFile":return "download"
        case "remove":return "editor"
        }
        return ""
    }
    function printDocument(op,value) {
        printing=true
        load(op,value,0,value==="scene"?{name:shell.scene.key}:undefined)
    }
    function beginImport(r) {
        let bridge = null
        try {
            const library = Qt.createComponent("TabletLibrary.qml")
            if (library.status !== Component.Ready) throw Error("Import component unavailable")
            bridge = library.createObject(panes)
            const id = bridge.submit(r.library, r.image, r.target || "")
            shell.request({op:"importStarted",value:id})
        } catch(e) {
            shell.request({op:"importFailed",value:bridge?.stage || "module"})
        } finally {
            if (bridge) bridge.destroy()
        }
    }
    Timer {
        id:downloadsRefresh
        interval:1250
        onTriggered:if (panes.mode==="downloads" && !panes.busy)
                        panes.load("downloads","",panes.rows.page)
    }

    function open(name) {
        const from = mode
        if (name==="renderer") rendererParent=from==="menu"?"menu":"settings"
        if (name==="customQuality") qualityParent=from
        if (from==="linkedPDF" && fetchingPDF) cancelTransfer()
        menuFocus = null
        if(name && shell.finding) shell.hideFind()
        if(name==="settings") chooseFrom=""
        if (name==="tabs") tabPage=Math.max(0,Math.floor(shell.tabList.findIndex(t=>t.id===shell.activeTab)/5))
        shell.keyboardOpen = false
        shell.problem = ""
        shell.forceActiveFocus()
        focusField = null
        alert = ""
        mode = name
        if (name!=="timings") timingRows=[]
        if (!name) {
            keyboardMode = false
            returnPoints = []
        } else if (keyboardMode) firstChoice(from)
    }
    function close() {
        if (!visible) return
        open("")
        settingsPasswords=false
        settingsAbout=false
        folderID="";query="";ordering=""
        context=({});identity=({});originMode="";chooseFrom=""
        section="general"
        clearParent="settings"
        chosen=({})
        rows=({items:[],page:0,total:0})
        offer = ({})
        edit = ({})
        listing = ({items:[], page:0, total:0})
        logins = ({items:[], page:0, count:0})
    }
    function dismissPanel() {
        if (busy) return
        shell.keyboardOpen = false
        if (mode === "settings" || mode === "bookmarks") close()
        else back()
    }
    function back() {
        if (busy) return
        if (shell.keyboardOpen) { shell.keyboardOpen = false; return }
        if (mode === "login") { answer(false); return }
        if (mode==="editor") {backToList();return}
        if (mode==="bookmarks" && query) {query="";load("bookmarks");return}
        if (mode==="bookmarks" && listing.parent) {showFolder(listing.parent);return}
        if (mode==="settings" && section!=="general") {section="general";return}
        const page=goBack()
        if (page) open(page)
        else close()
    }
    function key(value) {
        if (busy) return
        if (value === "Esc") { back(); return }
        if (value === "Tab") { navigate({key:Qt.Key_Tab, onScreen:true}); return }
        const form = mode==="settings"?preferencesLoader.item:body.item
        if(!form || typeof form.advance!=="function")return
        if (value === "Enter") { form.advance(); return }
        const f = focusField
        if (!f || f.readOnly) return
        alert = ""
        if (f.selectionStart !== f.selectionEnd) f.remove(f.selectionStart, f.selectionEnd)
        else if (value === "Backspace" && f.cursorPosition > 0)
            f.remove(f.cursorPosition-1, f.cursorPosition)
        if (value !== "Backspace") f.insert(f.cursorPosition, value)
    }
    function load(op, value, page, fields) {
        if (busy) return
        if(op==="getBookmark")removingMark=page===1
        if (op==="bookmarks" || ["removeBookmark","removeFolder","addBookmark","editBookmark","editFolder","addFolder","moveBookmark"].includes(op)) fields=bookmarkFields(fields)
        if (op==="passwords" && mode!=="passwords") settingsPasswords=mode==="settings"
        if (op==="info") settingsAbout=mode==="settings"
        if (op==="folders" && mode!=="folders") folderParent=mode
        if (op==="history" && mode!=="history") clearParent="history"
        busy = true
        alert = ""
        shell.submit({op:op, value:value || "", delta:page || 0, fields:fields || undefined})
    }
    function bookmark() {
        if (shell.star) load("getBookmark", shell.star)
        else load("bookmark")
    }
    function answer(yes) {
        const handle = offer.key
        close()
        shell.request({op:yes ? "acceptLogin" : "declineLogin", value:handle})
    }
    function editLogin(entry) {
        edit = {kind:"login", key:entry?.key || "", name:entry?.name || "",
                address:entry?.origin || logins.origin || "https://", long:!!entry?.long}
        open("editor")
    }
    function receive(r) {
        if (r.error) {
            if (mode==="linkedPDF" && (fetchingPDF || printing)) cancelTransfer()
            printing=false
            busy = false
            if (r.fatal || !visible) return false
            if (keyboardMode && mode==="linkedPDF") firstChoice()
            else if (keyboardMode && focusField) highlight(focusField)
            alert = r.error
            return true
        }
        if (r.status === "login" && r.login) {
            if (busy || fetchingPDF || mode === "editor" || mode === "remove" || shell.editingAddress) {
                shell.request({op:"declineLogin", value:r.login.key})
                return true
            }
            offer = r.login
            open("login")
            return true
        }
        if (r.status === "dismiss") { if (mode === "login") close(); return true }
        if (r.status === "savedLogin") {
            if (mode === "login") close()
            shell.notify("Login saved on this tablet")
            return true
        }
        if(r.status==="chooseDownload" && r.download){
            if (!!r.download.private !== shell.privateMode) return true
            pendingDownloads=pendingDownloads.concat([r.download]).slice(-32)
            promptDownload()
            return true
        }
        if(r.context) {busy=false;context=r.context;open("context");return true}
        if(r.identity) {
            busy=false
            if(r.identity.document!==shell.documentKey) {close();shell.notify("The page changed. Try again.");return true}
            identity=r.identity;settings=r.settings||settings
            open("identity");return true
        }
        if (r.status==="page" && ["identity","certificate","tracking","permissions"].includes(mode) &&
            (identity.document!==shell.documentKey || !!identity.secure!==(shell.security==="secure"))) close()
        if (r.status==="downloadChanged") {
            if (mode==="downloads") downloadsRefresh.restart()
            else if (!visible && !shell.editingAddress && !shell.reading) shell.notify("See Downloads for progress")
            return true
        }
        if (r.status==="pdfTransfer") {
            // A queued reply after cancellation must never start an import.
            if (mode!=="linkedPDF" || !fetchingPDF) return true
            if (r.download?.state==="complete") {
                fetchingPDF=false
                printDocument("importLinkedPDF",linkDestination.key)
            } else {
                pdfProgress=r.download?.caption||""
                pdfPoll.restart()
            }
            return true
        }
        if (r.status==="importPDF") {beginImport(r);return true}
        if (r.status==="printed") {
            const savedTo=mode==="linkedPDF"?linkDestination.title:folderLabel
            printing=false
            busy=false
            close()
            shell.notify("PDF saved in "+savedTo)
            return true
        }
        if (r.status==="timingLog") {
            busy=false
            if (shell.options.developer) {
                timingRows=r.timings||[]
                if (mode!=="timings") open("timings")
                else if (keyboardMode) firstChoice()
            }
            return true
        }
        if (r.options) {
            busy=false
            if (!shell.options.developer && section==="developer") section="general"
            if (r.status==="saveLayout"||r.status==="saveHome"||r.status==="saveFolder"||
                    r.status==="setClock"||r.status==="setRenderer"||r.status==="setJPEGQuality"||r.status==="setRenderPercent"||r.status==="saveSearch" && mode==="engines") {
                const destination=goBack()
                if (destination) open(destination)
                else close()
            } else if (keyboardMode && mode==="settings") firstChoice(mode)
            return true
        }
        if (r.panel) {
            busy=false
            if (keyboardMode && mode===r.status && menuFocus) {
                const previous = menuRows()
                const i = previous.findIndex(row => row.includes(menuFocus))
                if (i>=0) rememberChoice(i,previous[i].indexOf(menuFocus))
            }
            rows=r.panel
            open(r.status)
            if (r.status==="downloads" && rows.items.some(it=>it.state==="active")) downloadsRefresh.restart()
            return true
        }
        if (r.status === "page" || r.status === "launch") return false
        busy = false
        if (r.status === "loading") { if (visible && mode !== "login") close(); return false }
        if (r.info) { details = r.info; open("about"); return true }
        if (r.settings) {
            settings = r.settings
            if (r.status==="settings") {
                if (mode==="history") open("confirmData")
                else if (section==="home") {section="general";open("home")}
                else open("settings")
            } else if(r.status==="saveDestination"){section="downloads";open("settings")}
            else if (r.status==="clearData") {
                if(clearParent==="identity"){close();shell.notify("Site data cleared");return true}
                if (clearParent==="history") {load("history");return true}
                open("clear")
                alert="Selected browsing data cleared."
            } else if (r.status==="cookiePolicy") open("cookies")
            else open("settings")
            return true
        }
        if (r.passwords) { logins = r.passwords; open("passwords"); return true }
        if (r.edit) {
            edit = {kind:r.edit.folder?"folder":"bookmark", name:r.edit.name, address:r.edit.address, key:r.edit.guid,
                    parent:r.edit.parent||"",location:r.edit.location||"",tags:r.edit.tags||"",count:r.edit.count||0}
            open(removingMark?"remove":"editor")
            removingMark=false
            return true
        }
        if (r.list) {
            if (r.status==="bookmarks" && mode==="pickFolder") {
                folderChoices=r.list
                if (keyboardMode) firstChoice()
                return true
            }
            listing=r.list; folderID=listing.folder||""; open("bookmarks");return true
        }
        if (r.status === "bookmark") {
            if (mode === "bookmarks") load("bookmarks")
            else { close(); shell.notify("Bookmark saved. Tap the star to edit.") }
            return true
        }
        return false
    }

    PenInput { anchors.fill: parent; guard: panes.shell; onGesture: panes.back() }
    Loader {
        id:customLoader;property var owner:panes
        anchors.fill:parent;active:panes.mode==="customize"
        sourceComponent:Customize {shell:customLoader.owner.shell;panes:customLoader.owner}
    }
    Loader {
        id:logLoader;anchors.fill:parent;active:panes.showingLog;enabled:!panes.busy
        property var owner:panes
        sourceComponent:LogPage {panes:logLoader.owner;shell:logLoader.owner.shell}
    }
    Loader {
        id:preferencesLoader;anchors.fill:parent;active:panes.mode==="settings";enabled:!panes.busy
        property var owner:panes
        sourceComponent:Preferences {panes:preferencesLoader.owner;shell:preferencesLoader.owner.shell}
    }
    Rectangle {
        id: sheet
        visible:panes.mode!=="customize" && panes.mode!=="settings" && !panes.showingLog
        width: Math.min(panes.width - 16*panes.u, (panes.dropdown ? 340 : 554)*panes.u)
        height: stack.height + 24*panes.u
        x: panes.dropdown ? panes.width - width - 10*panes.u : (panes.width-width)/2
        y: panes.dropdown ? panes.shell.bar : Math.max(0,(panes.height-height)/2)
        radius: 8*panes.u
        border.width: Math.max(1,1.5*panes.u)
        border.color: "#212121"
        color: "#fafaf8"
        PenInput { anchors.fill: parent; guard: panes.shell }
        Column {
            id: stack
            x: 16*panes.u; y: 12*panes.u
            width: panes.inner
            spacing: 7*panes.u
            Loader {
                id: body
                width: parent.width
                enabled: !panes.busy
                sourceComponent: {
                    switch(panes.mode) {
                    case "menu": return menu
                    case "more": return more
                    case "context":return contextMenu
                    case "linkedPDF":return linkedPDF
                    case "jpegQuality":case "renderPercent":return imageOptions
                    case "customQuality":return qualityForm
                    case "displayMenu":return displayMenu
                    case "markMenu":return markMenu
                    case "historyMenu":return historyMenu
                    case "tabMenu":return tabMenu
                    case "filterBookmarks":return filterBookmarks
                    case "sortBookmarks":return sortBookmarks
                    case "pickFolder":return pickFolder
                    case "identity":return sitePanel
                    case "tracking":return tracking
                    case "permissions":return permissions
                    case "certificate":return certificate
                    case "destination":return destinationPage
                    case "newDestination":return newDestination
                    case "home": case "newDownload": return addressForm
                    case "history": return history
                    case "removeHistory": return removeHistory
                    case "downloads": return downloads
                    case "download":return download
                    case "deleteFile": return deleteFile
                    case "folders":return folders
                    case "tabs":return tabsPage
                    case "privateInfo":return privateInfo
                    case "print":return printPage
                    case "renderer":return rendererPage
                    case "clock":return clockPage
                    case "help": return help
                    case "about": return about
                    case "bookmarks": return bookmarks
                    case "passwords": return passwords
                    case "login": return login
                    case "editor": return editor
                    case "remove": return remove
                    case "engines": return engines
                    case "cookies": return cookies
                    case "clear": return clear
                    case "confirmData": return confirmData
                    default: return null
                    }
                }
            }
            Caption {
                visible: !!panes.alert || panes.busy
                text: panes.busy ? (panes.printing?"Saving PDF to My files…":"Working…") : panes.alert
                font.weight: Font.DemiBold
                maximumLineCount: 2
            }
        }
    }

    component Caption: Text {
        width: panes.inner
        color: "#222222"; font.family: "Noto Sans"; font.pixelSize: 16*panes.u
        textFormat: Text.PlainText; wrapMode: Text.Wrap
        elide: Text.ElideRight
    }
    component Button: ControlKey {
        id: button
        unit: panes.u; guard: panes.shell; framed: true
        property bool primary: false
        selected: panes.keyboardMode ? panes.menuFocus === button : primary
    }
    component Heading: Row {
        readonly property bool navigationHeader: true
        property string title
        property bool backButton: false
        Caption {
            width: panes.inner - 50*panes.u
            height: 48*panes.u
            verticalAlignment: Text.AlignVCenter
            font.pixelSize: 22*panes.u; font.weight: Font.DemiBold
            text: parent.title
        }
        Button { icon: parent.backButton ? "back" : "close"; title:parent.backButton ? "Back":"Close"; framed:false; onTapped: panes.back() }
    }
    component Rule: Rectangle { width: panes.inner; color:"#b6b6b2"; height:Math.max(1,panes.u) }
    component Entry: Rectangle {
        id: entry
        readonly property bool menuCurrent: panes.menuFocus === entry
        property string submenu: ""
        function activateMenuItem() { clicked() }
        property string label
        property string caption
        property string symbol
        property var mark:null
        property bool holdMenu:false
        signal held()
        property string tail
        signal clicked()
        width: panes.inner
        height: (caption ? 64 : panes.mode==="menu" ? 42 : 49)*panes.u
        radius: 5*panes.u
        color: hit.pressed || menuCurrent ? "#dadad7" : "transparent"
        border.color: "#202020"
        border.width: menuCurrent ? Math.max(2, 2*panes.u) : 0
        opacity: enabled ? 1 : .65
        Button {
            visible: !!entry.symbol; icon: entry.symbol; enabled:false; opacity:1
            anchors.verticalCenter: parent.verticalCenter
            framed:false; width:38*panes.u;height:Math.min(entry.height,48*panes.u)
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            // Long-press actions share one label column, including iconless rows.
            x: (panes.contextActions || entry.symbol || entry.mark ? 44 : 7)*panes.u
            width: entry.width - x - rightLabel.width - 12*panes.u
            Caption { width:parent.width; text:entry.label; font.pixelSize:(panes.mode==="menu"?16:17)*panes.u; maximumLineCount:1; wrapMode:Text.NoWrap }
            Caption { width:parent.width; visible:!!entry.caption; text:entry.caption; font.pixelSize:14*panes.u; color:"#484848"; maximumLineCount:1; wrapMode:Text.NoWrap }
        }
        Caption {
            id: rightLabel
            width: implicitWidth
            text: entry.tail; font.weight:Font.DemiBold
            font.pixelSize:(panes.mode==="menu"?14:16)*panes.u
            anchors.right:parent.right; anchors.rightMargin:6*panes.u
            anchors.verticalCenter: parent.verticalCenter
        }
        BookmarkIcon {visible:!!entry.mark;unit:panes.u;dataItem:entry.mark||({});shell:panes.shell;x:6*panes.u;anchors.verticalCenter:parent.verticalCenter}
        PenInput { id: hit; anchors.fill: parent; guard: panes.shell; holdMenu:entry.holdMenu; onGesture: (s,e,held)=>{if(held&&entry.holdMenu)entry.held();else entry.clicked()} }
    }

    Component {
        id: menu
        Column {
            Row {
                Entry { width:panes.inner-67*panes.u;label:"New Tab";symbol:"new";onClicked:panes.shell.action("newTab") }
                Button { title:"Tabs";icon:"tabs";width:67*panes.u;height:42*panes.u;framed:false;onTapped:panes.open("tabs") }
            }
            Entry { label:"New Private Window"; symbol:"private"; onClicked:panes.shell.action("privateTab") }
            Rule {}
            Entry { label:"History"; symbol:"history"; tail:"›"; onClicked:panes.load("history") }
            Entry { label:"Bookmarks"; symbol:"star"; tail:"›"; onClicked:panes.load("bookmarks") }
            Entry { label:"Downloads"; symbol:"downloads"; tail:"›"; onClicked:panes.load("downloads") }
            Entry { label:"Passwords"; symbol:"key"; tail:"›"; onClicked:panes.load("passwords") }
            Rule {}
            Entry { label:"Save as PDF"; symbol:"print"; onClicked:panes.open("print") }
            Entry { label:"Find in Page"; symbol:"find"; tail:"Ctrl+F";onClicked:panes.shell.showFind() }
            Row {
                Caption {text:"Zoom";width:panes.inner-212*panes.u;height:48*panes.u;verticalAlignment:Text.AlignVCenter;leftPadding:6*panes.u}
                Button { label:"−";title:"Zoom out";width:46*panes.u;enabled:panes.shell.zoom>30;onTapped:panes.shell.changeZoom(-1) }
                Button { label:panes.shell.zoom+"%";title:"Reset zoom";width:69*panes.u;framed:false;onTapped:panes.shell.changeZoom(0) }
                Button { label:"+";title:"Zoom in";width:46*panes.u;enabled:panes.shell.zoom<300;onTapped:panes.shell.changeZoom(1) }
                Button { icon:"full";title:"Full Screen";framed:false;onTapped:panes.shell.setReading(true) }
            }
            Entry {
                label:"Page rendering";symbol:"layers";submenu:"renderer"
                tail:panes.rendererName+"  ›"
                onClicked:panes.open(submenu)
            }
            Entry {
                label:"Image quality";symbol:"imageQuality";submenu:"jpegQuality"
                tail:(panes.shell.options.jpegQuality?"":"Auto ")+panes.shell.jpegQuality+"%  ›"
                onClicked:panes.open(submenu)
            }
            Entry {
                label:"Render resolution";symbol:"resolution";submenu:"renderPercent"
                tail:(panes.shell.fixedRender?"":"Auto ")+panes.shell.renderPercent+"%  ›"
                onClicked:panes.open(submenu)
            }
            Entry {
                visible: panes.shell.singlePage
                label: "Fit page"; symbol:"full"; tail:panes.shell.fitPage ? "On" : "Off"
                onClicked: {
                    panes.shell.fitPage = !panes.shell.fitPage
                    panes.shell.request({op:"fit", value:panes.shell.fitPage ? "page" : "site"})
                }
            }
            Rule {}
            Entry { label:"Settings"; symbol:"settings"; onClicked:panes.shell.preferences() }
            Entry { label:"More Tools"; tail:"›"; submenu:"more"; onClicked:panes.open(submenu) }
            Entry { label:"Help"; symbol:"info"; tail:"›"; submenu:"help"; onClicked:panes.open(submenu) }
            Rule {}
            Entry { label:"Quit"; symbol:"quit"; onClicked:panes.shell.close() }
        }
    }
    Component {
        id:more
        Column {
            Heading { title:"More Tools"; backButton:true }
            Rule {}
            Entry { label:"Customize Toolbar"; onClicked:panes.customize("more") }
            Entry { label:"Redraw"; symbol:"reload"; onClicked:panes.shell.action("paint") }
            Entry { label:"Send Escape"; tail:"Esc"; onClicked:panes.shell.action("key","Esc") }
            Entry { label:"Close tab"; enabled:panes.shell.tabs>1; symbol:"close"; onClicked:panes.shell.action("closeTab") }
        }
    }
    Component {
        id: help
        Column {
            Heading { title:"Help"; backButton:true }
            Rule {}
            Entry { label:"About Pallida"; onClicked: panes.load("info") }
            Entry { label:"Pallida user guide"; tail:"↗"; onClicked: panes.shell.action("go",panes.guideUrl) }
        }
    }
    Component {
        id: about
        Column {
            spacing:10*panes.u
            Heading { title:"About Pallida";backButton:true }
            Rule {}
            Row {
                spacing:18*panes.u
                Image {
                    id:aboutFox
                    objectName:"aboutFox"
                    source:"fox.svg"; sourceSize.width:90*panes.u; sourceSize.height:90*panes.u
                    property int taps:0
                    PenInput {
                        anchors.fill:parent;guard:panes.shell
                        onGesture:{
                            if (++aboutFox.taps===10) {
                                aboutFox.taps=0
                                panes.toggleDisplay("developer")
                            }
                        }
                    }
                }
                Column {
                    Caption { width:panes.inner-108*panes.u; text:"Pallida " + panes.details.version; font.pixelSize:26*panes.u; font.weight:Font.DemiBold }
                    Caption { width:panes.inner-108*panes.u; text:"reMarkable Paper Pro" }
                    Caption { width:panes.inner-108*panes.u; text:panes.details.arch }
                }
            }
            Caption { text:"With thanks to Mozilla and its contributors for the open source browser technology behind Pallida."; font.weight:Font.Medium }
            Caption { text:"Pallida is not officially associated with Mozilla or its products."; font.weight:Font.Medium }
            Caption { text:"Mozilla and Firefox are trademarks of Mozilla.org in the U.S. and other countries."; font.weight:Font.Medium }
            Caption { text:"Pallida by Erik Winblad."; font.weight:Font.Medium }
            Caption { text:"Development assistance from Codex and GPT-6.3 Astra." }
            Rule {}
            Entry { label:"Pallida on GitHub"; tail:"↗"; onClicked: panes.shell.action("go",panes.project) }
            Entry { label:"Pallida releases"; tail:"↗"; onClicked: panes.shell.action("go",panes.project+"/releases") }
            Entry { label:"License · MPL 2.0"; tail:"↗"; onClicked: panes.shell.action("go","https://www.mozilla.org/MPL/2.0/") }
        }
    }
    component Pager: Row {
        required property int page
        required property int total
        required property string op
        visible: total > 5
        Button { icon:"back"; title:"Previous"; enabled:parent.page>0; onTapped:panes.load(parent.op,"",parent.page-1) }
        Caption {
            width:panes.inner-100*panes.u; height:48*panes.u
            horizontalAlignment:Text.AlignHCenter; verticalAlignment:Text.AlignVCenter
            text:"Page "+(parent.page+1)+" of "+Math.ceil(parent.total/5)
        }
        Button { icon:"forward"; title:"Next"; enabled:(parent.page+1)*5<parent.total; onTapped:panes.load(parent.op,"",parent.page+1) }
    }
    function addMark(isDir) {
        edit={kind:isDir?"folder":"bookmark",name:"",address:isDir?"":"https://",parent:folderID,
              location:listing.name||"Pallida",tags:"",key:""}
        open("editor")
    }
    Component {
        id: bookmarks
        Column {
            Heading {title:panes.query?"Results for “"+panes.query+"”":panes.listing.parent?panes.listing.name:"Bookmarks";backButton:!!panes.query||!!panes.listing.parent}
            Rule {}
            Row {
                spacing:3*panes.u
                Button {label:"Add Bookmark";width:146*panes.u;onTapped:panes.addMark(false)}
                Button {label:"New Folder";width:118*panes.u;onTapped:panes.addMark(true)}
                Button {label:"Search";width:94*panes.u;onTapped:panes.open("filterBookmarks")}
                Button {label:"Sort";width:panes.inner-419*panes.u;onTapped:panes.open("sortBookmarks")}
                Button {title:panes.shell.star?"Edit this bookmark":"Bookmark current page";icon:panes.shell.star?"starred":"star";enabled:panes.shell.address.startsWith("https://");onTapped:panes.bookmark()}
            }
            Rule {}
            Caption {
                visible: !panes.listing.total
                topPadding:16*panes.u; bottomPadding:16*panes.u
                text:panes.query?"No bookmarks match. Try a different name, address or tag.":"Use the star in the address bar to save a page, or add a bookmark here."
            }
            Repeater {
                model: panes.listing.items
                Row {
                    id:saved
                    required property var modelData
                    Entry {
                        width:panes.inner-75*panes.u
                        mark:saved.modelData;label:mark.title;caption:mark.host+(mark.tags?"  ·  "+mark.tags:"")
                        tail:mark.folder?"›":""
                        holdMenu:true;onHeld:panes.bookmarkActions(mark)
                        onClicked:panes.openSaved(mark)
                    }
                    Button {
                        anchors.verticalCenter:parent.verticalCenter
                        label:"Edit";width:75*panes.u
                        onTapped:panes.load("getBookmark",saved.modelData.guid)
                    }
                }
            }
            Pager {page:panes.listing.page;total:panes.listing.total;op:"bookmarks"}
            Caption {
                visible:!!panes.listing.total
                topPadding:12*panes.u
                text:"Hold a bookmark or folder for more options."
                color:"#575754";font.pixelSize:14*panes.u
            }
        }
    }
    Component {
        id:filterBookmarks
        Column {
            spacing:12*panes.u
            function advance(){panes.query=term.input.text.trim();panes.load("bookmarks")}
            Heading {title:"Search Bookmarks";backButton:true}
            Field {id:term;label:"Name, address or tag";input.text:panes.query;input.maximumLength:120;Component.onCompleted:focusInput()}
            Choices {accept:"Search";onAccepted:parent.advance();onCancelled:panes.open("bookmarks")}
        }
    }
    Component {
        id:sortBookmarks
        Column {
            Heading {title:"Sort Bookmarks";backButton:true}
            Rule {}
            Repeater {
                model:[["Manual order",""],["Name","name"],["Most recently added","newest"]]
                Entry {
                    required property var modelData
                    label:modelData[0];tail:panes.ordering===modelData[1]?"Selected":""
                    onClicked:{panes.ordering=modelData[1];panes.load("bookmarks")}
                }
            }
        }
    }
    Component {
        id:pickFolder
        Column {
            Heading {title:"Choose folder";backButton:true}
            Rule {}
            Repeater {
                model:panes.folderChoices.folders||[]
                Entry {
                    required property var modelData
                    enabled:modelData.guid!==panes.edit.key
                    label:"    ".repeat(Math.min(5,modelData.depth||0))+modelData.title;symbol:"folder";tail:modelData.guid===panes.edit.parent?"Selected":""
                    onClicked:{
                        panes.edit.parent=modelData.guid
                        panes.edit.location=modelData.title
                        panes.open("editor")
                    }
                }
            }
            Row {
                visible:panes.folderChoices.folderTotal>5
                Button {title:"Previous";icon:"back";enabled:panes.folderChoices.folderPage>0;onTapped:panes.load("bookmarks","",panes.folderChoices.folderPage-1,{name:"choose"})}
                Caption {width:panes.inner-100*panes.u;anchors.verticalCenter:parent.verticalCenter;horizontalAlignment:Text.AlignHCenter;text:"Page "+(panes.folderChoices.folderPage+1)}
                Button {title:"Next";icon:"forward";enabled:(panes.folderChoices.folderPage+1)*5<panes.folderChoices.folderTotal;onTapped:panes.load("bookmarks","",panes.folderChoices.folderPage+1,{name:"choose"})}
            }
        }
    }
    Component {
        id: passwords
        Column {
            Heading { title:"Passwords";backButton:panes.settingsPasswords }
            Rule {}
            Entry {
                visible:!!panes.logins.origin
                label:"Ask to save on this site"
                enabled: !!panes.logins.saving
                caption: enabled ? panes.logins.origin : "Turn on password saving in Settings"
                tail:panes.logins.ask?"On":"Off"
                onClicked:panes.load(panes.logins.ask?"askOff":"askOn",panes.logins.key,panes.logins.page)
            }
            Entry { label:"Add password"; tail:"+"; onClicked:panes.editLogin(null) }
            Rule {}
            Caption {
                visible:!panes.logins.count
                topPadding:16*panes.u; bottomPadding:16*panes.u
                text:panes.logins.saving ? "No passwords saved yet. Pallida can offer to save your next sign-in." : "No passwords saved yet."
            }
            Repeater {
                model: panes.logins.items
                Entry {
                    required property var modelData
                    label: modelData.origin; caption:modelData.name || "No username"; tail:"Edit"
                    onClicked:panes.editLogin(modelData)
                }
            }
            Pager { page:panes.logins.page; total:panes.logins.count; op:"passwords" }
        }
    }
    component Choices: Row {
        id: choices
        required property string accept
        property string cancel: "Cancel"
        signal accepted()
        signal cancelled()
        spacing: 12*panes.u
        Button { width:(panes.inner-parent.spacing)/2; label:choices.cancel; onTapped:choices.cancelled() }
        Button { width:(panes.inner-parent.spacing)/2; label:choices.accept; primary:true; onTapped:choices.accepted() }
    }
    Component {
        id: login
        Column {
            spacing:13*panes.u
            Caption { text:panes.offer.change ? "Update password?" : "Save password?"; font.pixelSize:23*panes.u; font.weight:Font.DemiBold }
            Caption { text:panes.offer.origin || ""; maximumLineCount:8; font.weight:Font.DemiBold }
            Caption { text:"Anyone who opens Pallida on this tablet can use this saved login." }
            Choices {
                accept: panes.offer.change?"Update":"Save"; cancel:"Not now"
                onAccepted:panes.answer(true)
                onCancelled:panes.answer(false)
            }
        }
    }
    component Field: Column {
        id: field
        required property string label
        property string hint
        property bool masked: false
        property alias input: textBox
        width:panes.inner
        spacing:3*panes.u
        function focusInput() {
            if (textBox.readOnly) return
            if (panes.keyboardMode) { panes.highlight(textBox, panes.shell.keyboardOpen); return }
            textBox.forceActiveFocus()
            panes.focusField = textBox
            panes.shell.keyboardOpen = true
        }
        Caption { text:field.label; font.weight:Font.Medium }
        Rectangle {
            width:parent.width
            height:48*panes.u
            color:textBox.readOnly?"#eeeee9":"#ffffff"
            border.width:textBox.activeFocus?2*panes.u:Math.max(1,panes.u)
            border.color:textBox.activeFocus?"#161616":"#80807e"
            radius:5*panes.u
            Caption {
                visible: !textBox.text
                anchors.fill:parent; anchors.leftMargin:10*panes.u
                verticalAlignment:Text.AlignVCenter; text:field.hint; color:"#696966"
            }
            TextInput {
                id: textBox
                anchors.fill:parent; anchors.margins:8*panes.u
                verticalAlignment:Text.AlignVCenter
                clip:true
                maximumLength:256
                font.family:"Noto Sans"; font.pixelSize:17*panes.u
                echoMode:field.masked?TextInput.Password:TextInput.Normal
                passwordMaskDelay:0
                inputMethodHints:field.masked ? Qt.ImhSensitiveData | Qt.ImhHiddenText | Qt.ImhNoPredictiveText : Qt.ImhNone
                onActiveFocusChanged: if (activeFocus) panes.focusField = textBox
                onTextEdited: panes.alert = ""
                Keys.onPressed: event => panes.fieldKey(event)
                onAccepted: panes.key("Enter")
                Keys.onEscapePressed:panes.dismissPanel()
            }
            PenInput {
                anchors.fill:parent; guard:panes.shell
                onGesture: start => {
                    field.focusInput()
                    textBox.cursorPosition = textBox.positionAt(start.x - textBox.x,start.y - textBox.y)
                }
            }
        }
    }
    Component {
        id: editor
        Column {
            id: form
            readonly property bool loginEntry: panes.edit.kind === "login"
            readonly property bool existing: !!panes.edit.key
            readonly property bool folder:panes.edit.kind==="folder"
            function remember() {
                if(loginEntry)return
                panes.edit.name=nameBox.input.text
                panes.edit.address=urlBox.input.text
                panes.edit.tags=tagBox.input.text
            }
            spacing:9*panes.u
            function save() {
                if (panes.busy || panes.edit.long) return
                remember()
                if(folder) {
                    if(!nameBox.input.text.trim()){panes.alert="Enter a folder name.";return}
                    panes.shell.keyboardOpen=false
                    panes.load(existing?"editFolder":"addFolder",panes.edit.key,panes.listing.page,{name:panes.edit.name,parent:panes.edit.parent})
                    return
                }
                let address = urlBox.input.text.trim()
                if (!address.includes("://")) address = "https://" + address
                if (!/^https:\/\/[^\s@/?#]+([/?#][^\s]*)?$/i.test(address)) {
                    panes.alert = "Enter an HTTPS website without credentials."
                    return
                }
                if (loginEntry && !existing && !passwordBox.input.text) {
                    panes.alert = "Enter a password."
                    return
                }
                const op = loginEntry ? (existing?"editLogin":"addLogin") : (existing?"editBookmark":"addBookmark")
                panes.load(op,panes.edit.key,loginEntry ? panes.logins.page : panes.listing.page,
                           loginEntry?{name:nameBox.input.text,address:address,secret:passwordBox.input.text}:
                           {name:nameBox.input.text,address:address,tags:tagBox.input.text,parent:panes.edit.parent})
                passwordBox.input.clear()
                panes.shell.keyboardOpen = false
            }
            function advance() {
                if (panes.focusField === urlBox.input) nameBox.focusInput()
                else if (loginEntry && panes.focusField === nameBox.input) passwordBox.focusInput()
                else if (!loginEntry && !folder && panes.focusField===nameBox.input) tagBox.focusInput()
                else save()
            }
            Heading { backButton:true; title:form.loginEntry ? (form.existing ? "Edit password" : "Add password") : (form.folder?(form.existing?"Edit folder":"New Folder"):(form.existing?"Edit bookmark":"Add Bookmark")) }
            Caption { visible: !!panes.edit.long; text:"This username is too long to edit here." }
            Field {
                id:urlBox;visible:!form.folder
                label:form.loginEntry ? "Website" : "URL"
                input.text:panes.edit.address || ""
                input.maximumLength:2048
                input.readOnly:form.loginEntry && form.existing
            }
            Field { id:nameBox; label:form.loginEntry ? "Username" : "Name"; input.text:panes.edit.name || "" }
            Field {id:tagBox;visible:!form.loginEntry&&!form.folder;label:"Tags";hint:"Separate tags with commas";input.text:panes.edit.tags||""}
            Entry {
                visible:!form.loginEntry;symbol:"folder";label:"Location";tail:"›"
                caption:panes.edit.location || panes.listing.folders?.find(f=>f.guid===panes.edit.parent)?.title || panes.listing.name || "Pallida"
                onClicked:{
                    form.remember()
                    panes.folderChoices=({})
                    panes.open("pickFolder")
                    panes.load("bookmarks","",0,{name:"choose"})
                }
            }
            Field {
                id:passwordBox; visible:form.loginEntry; masked:true
                label:form.existing ? "New password" : "Password"
                hint:form.existing ? "Leave blank to keep the current password" : ""
            }
            Row {
                spacing:8*panes.u
                Button {
                    label:"Remove"; visible:form.existing; framed:false
                    width:110*panes.u
                    onTapped:{form.remember();panes.open("remove")}
                }
                Button { label:"Cancel"; width:form.existing ? panes.inner-278*panes.u : panes.inner-160*panes.u; onTapped:panes.backToList() }
                Button { label:"Save"; width:152*panes.u; primary:true; enabled:!panes.edit.long; onTapped:form.save() }
            }
        }
    }
    function backToList() {
        shell.keyboardOpen = false
        if (edit.kind === "login") open("passwords")
        else load("bookmarks","",listing.page)
    }
    Component {
        id: remove
        Column {
            spacing:13*panes.u
            readonly property bool password: panes.edit.kind === "login"
            Caption { text:parent.password ? "Remove saved login?" : panes.edit.kind==="folder"?"Remove folder?":"Remove bookmark?"; font.pixelSize:22*panes.u; font.weight:Font.DemiBold }
            Caption { text:panes.edit.name || ""; maximumLineCount:2 }
            Caption { text:panes.edit.address || ""; maximumLineCount:3; elide:Text.ElideMiddle }
            Caption { text:parent.password?"This removes the saved login from this tablet.":panes.edit.kind==="folder"?"All bookmarks and subfolders in this folder will also be removed.":"The bookmark will be removed from your library." }
            Choices {
                accept:"Remove"
                onAccepted:panes.load(parent.password?"removeLogin":panes.edit.kind==="folder"?"removeFolder":"removeBookmark",panes.edit.key,
                                      parent.password?panes.logins.page:panes.listing.page)
                onCancelled:panes.open("editor")
            }
        }
    }
    Component {
        id:engines
        Column {
            Heading {title:"Default search engine";backButton:true}
            Rule {}
            Repeater {
                model:["Google","Bing","DuckDuckGo","Brave","Startpage","Wikipedia"]
                Entry {
                    required property string modelData
                    label:modelData;tail:panes.shell.provider===modelData?"Selected":""
                    onClicked:panes.load("saveSearch",modelData)
                }
            }
        }
    }
    Component {
        id:cookies
        Column {
            Heading { title:"Cookies and site data"; backButton:true }
            Rule {}
            Entry {
                label:"Standard"; caption:"Isolate third-party cookies by site"
                tail:panes.settings.cookies===5?"Selected":""
                onClicked:panes.load("cookiePolicy",panes.settings.key,0,{name:"standard"})
            }
            Entry {
                label:"Block third-party cookies"; tail:panes.settings.cookies===1?"Selected":""
                onClicked:panes.load("cookiePolicy",panes.settings.key,0,{name:"cross"})
            }
            Entry {
                label:"Block all cookies"; tail:panes.settings.cookies===2?"Selected":""
                onClicked:panes.load("cookiePolicy",panes.settings.key,0,{name:"block"})
            }
            Rule {}
            Caption { text:"Blocking cookies can prevent sign-in and break embedded content. Reload open pages after changing this setting."; topPadding:14*panes.u }
        }
    }
    readonly property var clearOptions: ({
        site:["Current site","Removes cookies, storage and cached files for "+(settings.domain||"")+" and its subdomains. You may be signed out."],
        cookies:["All cookies and site data","Removes cookies and offline website data for every site. You may be signed out of all sites."],
        cache:["Cached files and pages","Removes temporary web files. Pages may take longer to load the next time."],
        history:["Browsing history","Removes the list of pages visited on this tablet."]
    })
    Component {
        id:clear
        Column {
            Heading { title:"Clear browsing data"; backButton:true }
            Rule {}
            Repeater {
                model:["site","cookies","cache","history"]
                Entry {
                    required property string modelData
                    visible:modelData !== "site" || !!panes.settings.domain
                    label:panes.clearOptions[modelData][0]
                    caption:modelData === "site" ? panes.settings.domain : "All time"
                    tail:"›"
                    onClicked:{panes.clearChoice=modelData; panes.open("confirmData")}
                }
            }
            Rule {}
            Caption { text:"Your saved passwords and bookmarks will stay on this tablet."; topPadding:14*panes.u }
        }
    }
    Component {
        id:confirmData
        Column {
            spacing:16*panes.u
            Caption { text:"Clear "+panes.clearOptions[panes.clearChoice][0].toLowerCase()+"?"; font.pixelSize:21*panes.u; font.weight:Font.DemiBold }
            Caption { text:panes.clearOptions[panes.clearChoice][1]; maximumLineCount:6 }
            Choices {
                accept:"Clear"
                onAccepted:panes.load("clearData",panes.settings.key,0,{name:panes.clearChoice})
                onCancelled:panes.back()
            }
        }
    }
    Component {
        id:contextMenu
        Column {
            readonly property bool selected:!!panes.context.selection
            readonly property bool plain:!panes.context.link && !panes.context.image && !selected
            Heading {title:panes.context.link||panes.context.image||panes.shell.site}
            Rule {}
            Entry {visible:!!panes.context.link;label:"Open Link in New Tab";symbol:"new";onClicked:panes.target("link","new")}
            Entry {visible:!!panes.context.link;label:"Open Link in New Private Window";symbol:"private";onClicked:panes.target("link","private")}
            Entry {visible:!!panes.context.link;label:"Bookmark Link";symbol:"star";onClicked:panes.target("link","bookmark")}
            Entry {visible:!!panes.context.link;label:"Copy Link";symbol:"copy";onClicked:panes.target("link","copy")}
            Entry {
                visible:!!panes.context.pdfName && !panes.importUnavailable
                label:"Save PDF to My files…";symbol:"folder";submenu:"linkedPDF"
                onClicked:{
                    panes.linkDestination={key:panes.shell.options.folder||"",title:panes.folderLabel}
                    panes.open("linkedPDF")
                }
            }
            Entry {visible:!!panes.context.link;label:"Save Link As…";symbol:"downloads";onClicked:panes.target("link","download")}
            Rule {visible:!!panes.context.link&&!!panes.context.image}
            Entry {visible:!!panes.context.image;label:"Open Image in New Tab";symbol:"new";onClicked:panes.target("image","new")}
            Entry {visible:!!panes.context.image;label:"Save Image As…";symbol:"downloads";onClicked:panes.target("image","download")}
            Entry {visible:!!panes.context.image;label:"Copy Image Link";symbol:"copy";onClicked:panes.target("image","copy")}
            Entry {visible:parent.selected;label:"Copy Selected Text";symbol:"copy";onClicked:{panes.shell.copyText(panes.context.selection);panes.close()}}
            Entry {visible:parent.selected;label:"Search with "+panes.shell.provider;symbol:"find";onClicked:panes.shell.action("search",panes.context.selection)}
            Entry {visible:parent.plain;label:"Back";symbol:"back";onClicked:panes.shell.action("back")}
            Entry {visible:parent.plain;label:"Forward";symbol:"forward";onClicked:panes.shell.action("forward")}
            Entry {visible:parent.plain;label:"Reload";symbol:"reload";onClicked:panes.shell.action("reload")}
            Entry {visible:parent.plain && !!panes.shell.address;label:"Copy Page Link";symbol:"copy";onClicked:panes.target("page","copy",panes.shell.documentKey)}
            Entry {visible:parent.plain && panes.shell.address.startsWith("https://");label:panes.shell.star?"Edit bookmark":"Bookmark this page";symbol:"star";onClicked:panes.bookmark()}
            Entry {visible:parent.plain;label:"Find in Page";symbol:"find";onClicked:panes.shell.showFind()}
            Entry {visible:parent.plain;label:"Save as PDF";symbol:"print";onClicked:panes.open("print")}
            Entry {visible:parent.plain && !!panes.shell.security;label:"Site Information";symbol:"info";onClicked:panes.load("identity",panes.shell.documentKey)}
        }
    }
    Component {
        id:markMenu
        Column {
            Heading {title:panes.chosen.title||"Bookmark";backButton:!!panes.originMode}
            Rule {}
            Entry {label:panes.chosen.folder?"Open Folder":"Open Bookmark";onClicked:panes.openSaved(panes.chosen)}
            Entry {visible:!panes.chosen.folder;label:"Open in New Tab";symbol:"new";onClicked:panes.target("bookmark","new",panes.chosen.guid)}
            Entry {visible:!panes.chosen.folder;label:"Open in New Private Window";symbol:"private";onClicked:panes.target("bookmark","private",panes.chosen.guid)}
            Entry {visible:!panes.chosen.folder;label:"Copy Link";symbol:"copy";onClicked:panes.target("bookmark","copy",panes.chosen.guid)}
            Rule {}
            Entry {label:panes.chosen.folder?"Edit Folder":"Edit Bookmark";onClicked:panes.load("getBookmark",panes.chosen.guid)}
            Entry {label:"Move Up";visible:!panes.ordering&&!panes.query;onClicked:panes.load("moveBookmark",panes.chosen.guid,panes.listing.page,{name:"up"})}
            Entry {label:"Move Down";visible:!panes.ordering&&!panes.query;onClicked:panes.load("moveBookmark",panes.chosen.guid,panes.listing.page,{name:"down"})}
            Entry {
                label:panes.chosen.folder?"Remove Folder":"Remove Bookmark"
                onClicked:panes.load("getBookmark",panes.chosen.guid,1)
            }
        }
    }
    Component {
        id:historyMenu
        Column {
            Heading {title:panes.chosen.title||"History";backButton:true}
            Rule {}
            Entry {label:"Open in New Tab";symbol:"new";onClicked:panes.target("history","new",panes.chosen.key)}
            Entry {label:"Open in New Private Window";symbol:"private";onClicked:panes.target("history","private",panes.chosen.key)}
            Entry {label:"Copy Link";symbol:"copy";onClicked:panes.target("history","copy",panes.chosen.key)}
            Entry {label:"Bookmark Page";symbol:"star";onClicked:panes.target("history","bookmark",panes.chosen.key)}
            Entry {label:"Remove from history";onClicked:panes.open("removeHistory")}
        }
    }
    Component {
        id:tabMenu
        Column {
            Heading {title:panes.chosen.title||"Tab";backButton:!!panes.originMode}
            Rule {}
            Entry {label:"Switch to Tab";onClicked:panes.shell.action("switchTab",panes.chosen.id)}
            Entry {label:"Duplicate Tab";symbol:"tabs";onClicked:panes.target("tab","duplicate",panes.chosen.id)}
            Entry {label:"Bookmark Tab";symbol:"star";onClicked:panes.target("tab","bookmark",panes.chosen.id)}
            Entry {label:"Copy Link";symbol:"copy";onClicked:panes.target("tab","copy",panes.chosen.id)}
            Entry {label:"New Tab";symbol:"new";onClicked:panes.shell.action("newTab")}
            Entry {label:"Close Tab";enabled:panes.shell.tabs>1;symbol:"close";onClicked:panes.shell.action("closeTab",panes.chosen.id)}
        }
    }
    Component {
        id:sitePanel
        Column {
            Heading {title:"Site Information"}
            Rule {}
            Caption {text:panes.identity.host||"";font.pixelSize:21*panes.u;font.weight:Font.DemiBold;maximumLineCount:2;topPadding:12*panes.u;bottomPadding:12*panes.u}
            Entry {
                label:panes.identity.secure?"Connection secure":"Connection not secure"
                symbol:panes.identity.secure?"secure":"insecure"
                caption:panes.identity.secure?panes.identity.protocol+" · "+panes.identity.issuer:"The browser could not verify this connection."
                tail:panes.identity.secure?"›":""
                onClicked:if(panes.identity.secure)panes.open("certificate")
            }
            Caption {
                visible:!panes.identity.secure;text:"Avoid entering passwords or personal details on this page."
                topPadding:8*panes.u;bottomPadding:12*panes.u
            }
            Rule {}
            Entry {
                visible:!!panes.identity.canProtect;label:"Enhanced Tracking Protection"
                tail:panes.identity.protection?"On":"Off";caption:"For this site"
                onClicked:panes.open("tracking")
            }
            Entry {label:"Permissions";symbol:"options";tail:"›";onClicked:panes.open("permissions")}
            Rule {}
            Entry {
                visible:!!panes.settings.domain;label:"Clear cookies and site data";caption:panes.settings.domain||""
                tail:"›";onClicked:{panes.clearChoice="site";panes.clearParent="identity";panes.open("confirmData")}
            }
        }
    }
    Component {
        id:certificate
        Column {
            spacing:8*panes.u
            Heading {title:"Connection secure";backButton:true}
            Rule {}
            Caption {text:panes.identity.host||"";font.weight:Font.DemiBold;maximumLineCount:2}
            Caption {text:panes.identity.protocol+" · "+panes.identity.cipher;maximumLineCount:2}
            Rule {}
            Repeater {
                model:[["Issued to","subject"],["Verified by","issuer"],["Valid from and to","validity"],["SHA-256 fingerprint","fingerprint"]]
                Column {
                    required property var modelData
                    Caption {text:parent.modelData[0];font.weight:Font.DemiBold}
                    Caption {text:panes.identity[parent.modelData[1]]||"";wrapMode:Text.WrapAnywhere;maximumLineCount:4}
                }
            }
        }
    }
    Component {
        id:tracking
        Column {
            spacing:13*panes.u
            Heading {title:"Tracking Protection";backButton:true}
            Caption {text:panes.identity.host||"";font.weight:Font.DemiBold;maximumLineCount:2}
            Caption {text:panes.identity.protection?"Turning protection off may help a broken site. Trackers on this site will be allowed.":"Turn protection back on to block known trackers on this site."}
            Caption {text:"This will reload the page. Unsaved edits may be lost."}
            Choices {accept:panes.identity.protection?"Turn Off":"Turn On";onAccepted:panes.load("tracking",panes.identity.document);onCancelled:panes.back()}
        }
    }
    Component {
        id:permissions
        Column {
            spacing:9*panes.u
            Heading {title:"Permissions";backButton:true}
            Caption {text:panes.identity.host||"";font.weight:Font.DemiBold;maximumLineCount:2}
            Caption {text:"Camera, microphone, location and notifications are disabled on this tablet."}
            Rule {}
            Caption {visible:!panes.identity.permissions?.length;text:"No special permissions for this site."}
            Repeater {
                model:panes.identity.permissions||[]
                Caption {required property string modelData;text:modelData;maximumLineCount:1}
            }
            Entry {visible:!!panes.identity.permissions?.length;label:"Reset site permissions";onClicked:panes.load("resetPermissions",panes.identity.document)}
        }
    }
    Component {
        id:destinationPage
        Column {
            readonly property bool moving:panes.chooseFrom==="prompt" || panes.chooseFrom==="download"
            readonly property string location:moving?panes.chosen.location||"Downloads":panes.settings.download||"Downloads"
            Heading {title:"Save files to";backButton:true}
            Rule {}
            Caption {
                text:parent.moving?(panes.chosen.title||"File")+" · Saved in "+parent.location+". Choose another folder to move it.":"Choose a folder inside Pallida’s private Downloads folder."
                topPadding:10*panes.u;bottomPadding:10*panes.u;maximumLineCount:3
            }
            Repeater {
                model:(parent.moving?panes.chosen.locations:panes.settings.locations)||["Downloads","Documents","Books","Images"]
                Entry {
                    required property string modelData
                    symbol:"folder";label:modelData;tail:parent.location===modelData?"Selected":""
                    onClicked:panes.destination(modelData,panes.settings.askWhere)
                }
            }
            Rule {}
            Entry {symbol:"new";label:"Choose another folder";onClicked:panes.open("newDestination")}
        }
    }
    Component {
        id:newDestination
        Column {
            spacing:12*panes.u
            function advance(){
                const name=custom.input.text.trim()
                if (!name){panes.alert="Enter a folder name.";return}
                panes.shell.keyboardOpen=false
                panes.destination(name,panes.settings.askWhere)
            }
            Heading {title:"Download folder";backButton:true}
            Caption {text:"Choose or create a folder in Downloads. Begin with a letter or number. Spaces, hyphens and underscores are allowed."}
            Field {id:custom;label:"Folder name";input.maximumLength:32}
            Choices {accept:"Select";onAccepted:parent.advance();onCancelled:panes.back()}
        }
    }
    Component {
        id:addressForm
        Column {
            id:form
            readonly property bool home:panes.mode==="home"
            spacing:12*panes.u
            function advance() {
                let address=target.input.text.trim()
                if (home && !address) {
                    panes.shell.keyboardOpen=false
                    panes.load("saveHome","about:blank")
                    return
                }
                if (!address.includes("://")) address="https://"+address
                if (!/^https:\/\/[^\s@/?#]+([/?#][^\s]*)?$/i.test(address) || home&&/[?#]/.test(address)) {
                    panes.alert=home?"Enter an HTTPS address without a query or fragment.":"Enter a valid HTTPS download link."
                    return
                }
                panes.shell.keyboardOpen=false
                panes.load(home?"saveHome":"startDownload",address)
            }
            Heading {title:form.home?"Home":"New download";backButton:true}
            Rule {}
            Caption {text:form.home?"Choose the address for the Home button. Leave it blank for a new tab.":"Enter the HTTPS link to a file. Downloads stay on the tablet until you delete them."}
            Field {
                id:target; label:form.home?"Home page":"File address"
                input.maximumLength:2048
                input.text:form.home ? (panes.shell.options.home === "about:blank" ? "" : panes.shell.options.home) : "https://"
            }
            Row {
                visible:form.home;spacing:10*panes.u
                Button {label:"Use Current Page";width:(panes.inner-parent.spacing)/2;enabled:panes.shell.address.startsWith("https://");onTapped:target.input.text=panes.shell.address}
                Button {label:"Restore Default";width:(panes.inner-parent.spacing)/2;onTapped:target.input.text=""}
            }
            Choices {accept:form.home?"Save":"Download";onAccepted:form.advance();onCancelled:panes.open(form.home?"settings":"downloads")}
        }
    }
    Component {
        id:tabsPage
        Column {
            Heading {title:"Tabs"}
            Rule {}
            Entry {label:"New tab";symbol:"new";onClicked:panes.shell.action("newTab")}
            Entry {label:"New private window";symbol:"private";onClicked:panes.shell.action("privateTab")}
            Rule {}
            Repeater {
                model:panes.shell.tabList.slice(panes.tabPage*5,panes.tabPage*5+5)
                Row {
                    id:tab
                    required property var modelData
                    Entry {
                        width:panes.inner-55*panes.u
                        label:tab.modelData.title;symbol:tab.modelData.private?"private":"tabs"
                        caption:(tab.modelData.private?"Private":"Regular")+(tab.modelData.id===panes.shell.activeTab?" · Current tab":"")
                        holdMenu:true;onHeld:panes.tabActions(tab.modelData)
                        onClicked:panes.shell.action("switchTab",tab.modelData.id)
                    }
                    Button {title:"Close tab";icon:"close";enabled:panes.shell.tabs>1;anchors.verticalCenter:parent.verticalCenter;onTapped:panes.shell.action("closeTab",tab.modelData.id)}
                }
            }
            Row {
                visible:panes.shell.tabs>5
                Button {title:"Previous";icon:"back";enabled:panes.tabPage>0;onTapped:panes.tabPage--}
                Caption {width:panes.inner-100*panes.u;text:"Page "+(panes.tabPage+1);horizontalAlignment:Text.AlignHCenter;anchors.verticalCenter:parent.verticalCenter}
                Button {title:"Next";icon:"forward";enabled:(panes.tabPage+1)*5<panes.shell.tabs;onTapped:panes.tabPage++}
            }
        }
    }
    Component {
        id:privateInfo
        Column {
            spacing:12*panes.u
            Heading {title:"Private Browsing"}
            Rule {}
            Caption {text:"Private tabs are separate from regular tabs. Close all private tabs to discard their cookies and site data."}
            Caption {text:"Bookmarks, downloaded files and saved PDFs remain. Private browsing does not hide activity from websites or your network."}
            Entry {label:"Close this private tab";visible:panes.shell.tabs>1;symbol:"close";onClicked:panes.shell.action("closeTab")}
            Entry {label:"New regular tab";symbol:"new";onClicked:panes.shell.action("normalTab")}
        }
    }
    Component {
        id:history
        Column {
            Heading {title:"History"}
            Rule {}
            Entry {
                label:"Clear browsing history";enabled:panes.rows.total>0
                onClicked:{panes.clearParent="history";panes.clearChoice="history";panes.load("settings")}
            }
            Rule {}
            Caption {visible:!panes.rows.total;topPadding:18*panes.u;bottomPadding:18*panes.u;text:"No pages in your browsing history."}
            Repeater {
                model:panes.rows.items
                Row {
                    id:visit
                    required property var modelData
                    Entry {width:panes.inner-62*panes.u;label:visit.modelData.title;holdMenu:true;onHeld:{panes.chosen=visit.modelData;panes.open("historyMenu")}
caption:visit.modelData.caption;onClicked:panes.load("openHistory",visit.modelData.key)}
                    Button {title:"Remove from history";icon:"close";framed:false;anchors.verticalCenter:parent.verticalCenter;onTapped:{panes.chosen=visit.modelData;panes.open("removeHistory")}}
                }
            }
            ResultPager {op:"history"}
        }
    }
    Component {
        id:removeHistory
        Column {
            spacing:14*panes.u
            Caption {text:"Remove from history?";font.pixelSize:22*panes.u;font.weight:Font.DemiBold}
            Caption {text:panes.chosen.title||"";maximumLineCount:2}
            Caption {text:"This removes visits to this page from your history. Bookmarks will stay."}
            Choices {accept:"Remove";onCancelled:panes.back();onAccepted:panes.load("removeHistory",panes.chosen.key,panes.rows.page)}
        }
    }
    component ResultPager: Row {
        id:resultPager
        required property string op
        visible:panes.rows.page>0 || !!panes.rows.more
        Button {title:"Previous";icon:"back";enabled:panes.rows.page>0;onTapped:panes.load(resultPager.op,"",panes.rows.page-1)}
        Caption {
            width:panes.inner-100*panes.u;anchors.verticalCenter:parent.verticalCenter
            horizontalAlignment:Text.AlignHCenter
            text:"Page "+(panes.rows.page+1)
        }
        Button {title:"Next";icon:"forward";enabled:!!panes.rows.more;onTapped:panes.load(resultPager.op,"",panes.rows.page+1)}
    }
    Component {
        id:folders
        Column {
            Heading {title:panes.folderParent==="linkedPDF"?"Save this PDF to":"Save PDFs to";backButton:true}
            Rule {}
            Caption {text:"Choose a folder in My files. Pallida PDFs is created on your first save there.";topPadding:8*panes.u;bottomPadding:8*panes.u}
            Repeater {
                model:panes.rows.items
                Entry {
                    required property var modelData
                    label:modelData.title; caption:modelData.caption
                    tail:modelData.key===(panes.folderParent==="linkedPDF"?panes.linkDestination.key:(panes.shell.options.folder||""))?"Selected":""
                    onClicked:{
                        if (panes.folderParent==="linkedPDF") {
                            panes.linkDestination=modelData
                            panes.open("linkedPDF")
                        } else panes.load("saveFolder",modelData.key)
                    }
                }
            }
            ResultPager {op:"folders"}
        }
    }
    Component {
        id:imageOptions
        Column {
            id:picker
            readonly property bool jpeg:panes.mode==="jpegQuality"
            Heading {title:picker.jpeg?"Image quality":"Render resolution";backButton:true}
            Rule {}
            Caption {
                topPadding:9*panes.u;bottomPadding:9*panes.u
                text:picker.jpeg?"Higher JPEG quality preserves more detail but sends larger images.":
                     "Higher resolutions fit more of the page on screen and make text smaller. Use Zoom to enlarge it."
            }
            Repeater {
                model:picker.jpeg?panes.shell.jpegChoices:panes.shell.renderChoices
                Entry {
                    required property int modelData
                    label:modelData?modelData+"%":"Automatic"
                    caption:{
                        if (picker.jpeg) {
                            switch (modelData) {
                            case 0:return "93% normally, 100% when zoomed in"
                            case 50:return "Smallest image, softer text"
                            case 75:return "Smaller image with moderate detail"
                            case 93:return "High quality for everyday reading"
                            case 100:return "Most detail for fine print and illustrations"
                            default:return "Custom quality"
                            }
                        }
                        if (!modelData) return "50% normally, 100% in Full Screen"
                        const size = panes.shell.viewport(modelData / 100)
                        return size.width+" × "+size.height+" pixels"
                    }
                    tail:modelData===(panes.shell.options[panes.mode]||0)?"Selected":""
                    onClicked:panes.load(picker.jpeg?"setJPEGQuality":"setRenderPercent","",modelData)
                }
            }
            Entry {visible:picker.jpeg;label:"Custom quality…";tail:"›";submenu:"customQuality";onClicked:panes.open(submenu)}
            Rule {}
            Caption {
                topPadding:9*panes.u
                text:picker.jpeg?"A fixed quality applies at every zoom level.":
                     "Automatic keeps the same text size in Full Screen. A fixed percentage sets the page width and height in both views."
            }
        }
    }
    Component {
        id:qualityForm
        Column {
            spacing:10*panes.u
            function advance() {
                const text=quality.input.text.trim()
                if (!/^[0-9]{1,3}$/.test(text) || Number(text)<1 || Number(text)>100) {
                    panes.alert="Enter a whole number from 1 to 100."
                    quality.input.selectAll()
                    return
                }
                panes.shell.keyboardOpen=false
                panes.load("setJPEGQuality","custom",Number(text))
            }
            Heading {title:"Custom image quality";backButton:true}
            Field {
                id:quality
                label:"JPEG quality (%)"
                input.objectName:"customJPEG"
                input.inputMethodHints:Qt.ImhDigitsOnly|Qt.ImhNoPredictiveText
                Component.onCompleted: {
                    input.text=String(panes.shell.options.customJPEG || panes.shell.jpegQuality)
                    focusInput()
                    input.selectAll()
                }
            }
            Caption {text:"Choose 1 to 100. Pallida keeps your last custom percentage alongside the presets."}
            Choices {accept:"Apply";onAccepted:parent.advance();onCancelled:panes.open(panes.qualityParent)}
        }
    }
    component DisplayChoices: Grid {
        id:choices
        required property var levels
        required property int current
        required property string name
        signal picked(int value)
        columns: levels.length>7 ? 7 : levels.length
        spacing:6*panes.u
        Repeater {
            model:choices.levels
            Button {
                required property int modelData
                width:(panes.inner-choices.spacing*(choices.columns-1))/choices.columns
                label:modelData===-1?"Edit…":modelData?modelData+"%":"Auto"
                title:choices.name+" "+label
                selected:choices.current===modelData
                onTapped:choices.picked(modelData)
            }
        }
    }
    Component {
        id:displayMenu
        Column {
            spacing:10*panes.u
            Heading {title:"Page display"}
            Rule {}
            Caption {text:"Image quality";font.weight:Font.DemiBold}
            DisplayChoices {
                name:"JPEG";levels:panes.shell.jpegChoices.concat([-1]);current:panes.shell.options.jpegQuality||0
                onPicked:value=>value===-1?panes.open("customQuality"):panes.load("setJPEGQuality","",value)
            }
            Caption {text:"Render resolution";font.weight:Font.DemiBold}
            DisplayChoices {
                name:"Size";levels:panes.shell.renderChoices;current:panes.shell.options.renderPercent||0
                onPicked:value=>panes.load("setRenderPercent","",value)
            }
            Caption {text:"Page zoom";font.weight:Font.DemiBold}
            DisplayChoices {
                name:"Zoom";levels:panes.shell.zoomLevels;current:panes.shell.zoom
                onPicked:value=>{panes.close();panes.shell.request({op:"zoom",delta:value})}
            }
        }
    }
    Component {
        id:linkedPDF
        Column {
            spacing:10*panes.u
            Heading {title:"Save PDF to My files";backButton:true}
            Rule {}
            Caption {text:panes.context.pdfName||"";font.weight:Font.DemiBold;maximumLineCount:2}
            Caption {text:panes.context.link||"";maximumLineCount:1}
            Entry {
                label:"Save to";caption:panes.linkDestination.title||"";tail:enabled?"›":""
                enabled:!panes.fetchingPDF
                onClicked:panes.load("folders")
            }
            Rule {}
            Caption {
                visible:!panes.fetchingPDF && !panes.printing
                text:"Save the original PDF here. This choice applies once and leaves no copy in Downloads. Limit 64\u00a0MiB."
            }
            Caption {
                visible:panes.shell.privateMode
                text:"This PDF stays in My files after private browsing ends and can sync with your account."
            }
            Choices {
                visible:!panes.fetchingPDF && !panes.printing
                accept:"Save";onCancelled:panes.close()
                onAccepted:{
                    panes.alert=""
                    panes.pdfProgress=""
                    panes.fetchingPDF=true
                    if (panes.keyboardMode) panes.firstChoice()
                    panes.shell.request({op:"fetchPDF"})
                }
            }
            Caption {visible:panes.fetchingPDF; text:"Downloading PDF…  "+panes.pdfProgress}
            Button {visible:panes.fetchingPDF;label:"Cancel";width:panes.inner;onTapped:panes.close()}
        }
    }
    Component {
        id:clockPage
        Column {
            spacing:7*panes.u
            Heading {title:"Clock";backButton:true}
            Rule {}
            Repeater {
                model:[["12h","12-hour (AM/PM)","2:35 PM"],["24h","24-hour","14:35"],["off","Off","Hide the clock."]]
                Entry {
                    required property var modelData
                    label:modelData[1];caption:modelData[2]
                    tail:(panes.shell.options.clock||"12h")===modelData[0]?"Selected":""
                    onClicked:panes.load("setClock",modelData[0])
                }
            }
            Caption {visible:!panes.shell.options.statusBar;text:"Turn on Status Bar in Appearance to see the clock."}
        }
    }
    Component {
        id:rendererPage
        Column {
            spacing:7*panes.u
            Heading {title:"Page rendering";backButton:true}
            Rule {}
            Entry {
                label:"Paper";caption:"Draw text and images separately. Default."
                tail:panes.shell.options.renderer==="native"?"Selected":""
                onClicked:panes.load("setRenderer","native")
            }
            Entry {
                label:"Compatibility";caption:"Use if a page looks wrong or won’t display."
                tail:panes.shell.options.renderer!=="native"?"Selected":""
                onClicked:panes.load("setRenderer","standard")
            }
            Rule {}
            Caption {text:"Private tabs and local files always use Compatibility."}
            Caption {visible:!!panes.shell.options.developer;text:"Latest frame";font.weight:Font.DemiBold;topPadding:7*panes.u}
            Caption {visible:!!panes.shell.options.developer;text:panes.shell.sampleCaption()}
            Caption {visible:!!panes.shell.options.developer && !!text;text:panes.shell.sampleReason()}
        }
    }
    Component {
        id:printPage
        Column {
            spacing:10*panes.u
            Heading {title:"Save as PDF"}
            Rule {}
            Caption {
                visible:panes.importUnavailable
                text:"Pallida can’t save to My files on this setup. To download a PDF, hold its link and choose Save Link As…"
                topPadding:8*panes.u;bottomPadding:8*panes.u
            }
            Column {
                visible:!panes.importUnavailable
                spacing:10*panes.u
                Entry {label:"Save to";caption:panes.folderLabel;tail:"›";onClicked:panes.load("folders")}
                Rule {}
                Entry {
                    visible:panes.shell.canPrintScene
                    label:"Visible area with text"
                    caption:panes.shell.scene?.simplifiedEffects ?
                        "Selectable text with simplified styling." : "Keep text selectable and searchable."
                    onClicked:panes.printDocument("print","scene")
                }
                Entry {
                    label:"Visible area (image only)";caption:"Text can’t be selected or searched."
                    onClicked:panes.printDocument("print","visible")
                }
                Entry {label:"Whole page";caption:"Use the site’s print layout.";onClicked:panes.printDocument("print","whole")}
                Caption {visible:panes.shell.privateMode;text:"This PDF will remain in My files after private browsing ends."}
            }
        }
    }
    Component {
        id:downloads
        Column {
            Heading {title:"Downloads"}
            Rule {}
            Row {
                spacing:8*panes.u
                Button {label:"New download";width:182*panes.u;onTapped:panes.open("newDownload")}
                Button {label:"Clear list";width:panes.inner-306*panes.u;enabled:panes.rows.total>0;onTapped:panes.load("clearDownloads")}
                Button {title:"Download settings";icon:"settings";onTapped:panes.shell.preferences("downloads")}
                Button {title:"Refresh";icon:"reload";onTapped:panes.load("downloads","",panes.rows.page)}
            }
            Caption {visible:!panes.rows.total;topPadding:16*panes.u;bottomPadding:16*panes.u;text:"No downloads yet. Tap a download link or enter a file address."}
            Repeater {
                model:panes.rows.items
                Entry {
                    required property var modelData
                    label:modelData.title;caption:modelData.caption;tail:"›"
                    onClicked:{panes.chosen=modelData;panes.open("download")}
                }
            }
            ResultPager {op:"downloads"}
            Rule {}
            Caption {text:panes.shell.privateMode?"Private downloads leave files on the tablet when you close the window.":"Clearing the list keeps the files on the tablet.";topPadding:8*panes.u}
        }
    }
    Component {
        id:download
        Column {
            id:transfer
            readonly property string phase:panes.chosen.state||""
            function act(op) {panes.load(op,panes.chosen.key,panes.rows.page)}
            Heading {title:"Download";backButton:true}
            Rule {}
            Caption {text:panes.chosen.title||"";maximumLineCount:3;topPadding:14*panes.u;font.weight:Font.DemiBold}
            Caption {text:panes.chosen.caption||"";bottomPadding:14*panes.u}
            Rule {}
            Entry {label:"Save files to";caption:panes.chosen.location||"Downloads";visible:transfer.phase==="complete";onClicked:{panes.chooseFrom="download";panes.open("destination")}}
            Entry {label:"Open file";visible:transfer.phase==="complete"&&!!panes.chosen.view;onClicked:transfer.act("viewDownload")}
            Entry {label:"Save to My files";caption:panes.folderLabel;visible:!panes.importUnavailable&&transfer.phase==="complete"&&!!panes.chosen.pdf;onClicked:panes.printDocument("importDownload",panes.chosen.key)}
            Entry {label:"Pause";visible:transfer.phase==="active";onClicked:transfer.act("pauseDownload")}
            Entry {label:transfer.phase==="failed"?"Retry":"Resume";visible:transfer.phase==="paused"||transfer.phase==="failed";onClicked:transfer.act("resumeDownload")}
            Entry {label:"Cancel download";visible:transfer.phase==="active"||transfer.phase==="paused";onClicked:transfer.act("cancelDownload")}
            Entry {label:"Remove from list";visible:!["active","paused"].includes(transfer.phase);onClicked:transfer.act("forgetDownload")}
            Entry {label:"Delete file";visible:transfer.phase==="complete";onClicked:panes.open("deleteFile")}
        }
    }
    Component {
        id:deleteFile
        Column {
            spacing:14*panes.u
            Caption {text:"Delete this downloaded file?";font.pixelSize:22*panes.u;font.weight:Font.DemiBold}
            Caption {text:panes.chosen.title||"";maximumLineCount:3}
            Caption {text:"The file will be permanently deleted from Pallida. Copies in My files will stay."}
            Choices {accept:"Delete";onCancelled:panes.back();onAccepted:panes.load("deleteDownload",panes.chosen.key,panes.rows.page)}
        }
    }
}
