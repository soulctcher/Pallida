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
    // A site may handle a link itself or cancel it. Acknowledging the click
    // must not enable Stop or keep the toolbar busy indefinitely.
    Timer {
        id: openingLink
        interval: 5500
        property bool contentChanged: false
    }
    onLoadingChanged: if (loading) openingLink.stop()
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
             "openHistory","viewDownload","tracking"].includes(cmd.op) ||
            (cmd.op==="target" && ["new","private","duplicate","open"].includes(cmd.value))) {
            hideFind()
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
    property bool connected: false
    property bool ready: false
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
        hideFind()
        panels.section=section || "general"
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
    readonly property real density: Math.max(.8, Math.min(3.4, u))
    readonly property int pageWidth: Math.min(2160, Math.max(250, Math.round(page.width / density)))
    readonly property int pageHeight: Math.min(2160, Math.max(100, Math.round(page.height / density)))
    readonly property real resolution: Math.min(Math.sqrt(3980000 / (pageWidth * pageHeight)),
                                               reading ? density : Math.max(1, density / 2))

    readonly property string defaultLayout: "back,forward,reload,home,address,keyboard"
    property var options: ({home:"",layout:defaultLayout,bar:false,folder:""})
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
        case "keyboard":keyboardOpen=!keyboardOpen;break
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
            request({op:op, w:pageWidth, h:pageHeight, scale:resolution, value:keyboardOpen && !editingAddress && !finding && !panels.visible ? "input" : ""})
    }
    function action(op, value) {
        panels.close()
        if(["go","visit","home","newTab","privateTab","normalTab","closeTab","switchTab","nextTab","reload","back","forward","openBookmark","openHistory"].includes(op)) {
            hideFind()
            security=""
            documentKey=""
        }
        pendingAddress = op==="newTab" || op==="privateTab" || op==="normalTab"
        if (pendingAddress || op==="closeTab" || op==="switchTab" || op==="nextTab") {
            if (editingAddress) endEdit(false)
            input.text=""
            keyboardOpen=false
            display.source=""
        }
        problem = ""
        if (!fatal) submit({op:op, value:value || ""})
    }
    function receive(r) {
        if (typeof r.near === "boolean") {
            proximityAvailable = true
            if (penNear && !r.near) markContact()
            penNear = r.near
            return
        }
        connected = true
        if (r.status==="opening") {
            if (!loading && !fatal && !editingAddress && !panels.visible) {
                openingLink.contentChanged=false
                openingLink.restart()
            }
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
            options = r.options
            if (r.status==="setBar") refreshBookmarks()
            if (r.status==="options") return
        }
        if (r.status==="bar") { favorites=r.list?.items||[]; return }
        if (["bookmark","removeBookmark","editBookmark","addBookmark","addFolder","editFolder","removeFolder","moveBookmark"].includes(r.status)) refreshBookmarks()
        if (r.status==="page") {
            // An unchanged frame or a route change alone can arrive while
            // the old content is still visible. Wait for the content paint.
            if (openingLink.running && (openingLink.contentChanged || r.loading || r.editing ||
                    activeTab!==(r.active||"") || documentKey!==(r.document||"")))
                openingLink.stop()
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
                reading = false
                editingAddress = false
                keyboardOpen = false
                panels.close()
            }
            problem = r.error
            if (!loading) status = ""
            if (!fatal) problemTimer.restart()
            return
        }
        if (r.status === "launch") status = starting

        if (r.status !== "page") return
        if (!ready) problem = ""
        site = r.site || "Pallida"
        address = r.address || ""
        tabs = r.tabs || 1
        singlePage = !!r.reader
        if (r.image) display.source = r.image
        ready = true
        status = awaitingNavigation || r.loading ? loadingText : ""
        if (!panels.visible && !editingAddress && !finding && (tappedPage || fieldFocused !== !!r.editing)) {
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
    function edit() {
        openingLink.stop()
        panels.close()
        editingAddress = true
        hideFind()
        input.text = address || ""
        keyboardOpen = true
        input.forceActiveFocus()
        input.selectAll()
    }
    function endEdit(openPage) {
        if (openPage && !input.text.trim()) return
        const value = input.text.trim()
        editingAddress = false
        keyboardOpen = false
        root.forceActiveFocus()
        if (openPage) {
            const route=/^about:preferences(?:#(general|search|downloads|privacy|home|appearance|passwords))?$/i.exec(value)
            if(route) preferences((route[1]||"general").toLowerCase())
            else action("visit",value)
        }
    }
    function key(value) {
        if (panels.visible) { panels.key(value); return }
        if (finding) {finder.key(value);return}
        if (!editingAddress) { action("key", value); return }
        if (value === "Enter") { endEdit(true); return }
        if (value === "Esc") { endEdit(false); return }
        if (value === "Tab") return
        if (input.selectionStart !== input.selectionEnd)
            input.remove(input.selectionStart, input.selectionEnd)
        else if (value === "Backspace" && input.cursorPosition > 0)
            input.remove(input.cursorPosition-1, input.cursorPosition)
        if (value !== "Backspace") input.insert(input.cursorPosition, value)
    }
    function setReading(value) {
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
    // The host window can dispatch shortcuts before ordinary key presses.
    // Claim only the keys handled by this focused browser.
    Keys.onShortcutOverride: event => {
        const menuKey = panels.dropdown && (event.modifiers & ~Qt.KeypadModifier) === 0 &&
            [Qt.Key_Up, Qt.Key_Down, Qt.Key_Left, Qt.Key_Right, Qt.Key_Return, Qt.Key_Enter].includes(event.key)
        if (menuKey || menuShortcut(event) ||
            (event.key === Qt.Key_Escape && (panels.visible || loading || (ready && !fatal))))
            event.accepted = true
    }
    Keys.onPressed: event => {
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
        if (event.key === Qt.Key_Tab && (event.modifiers & Qt.ControlModifier)) return
        if (panels.visible) {
            event.accepted = true
            if (event.key === Qt.Key_Escape) {
                if (!event.isAutoRepeat) panels.dismissPanel()
            } else if (panels.dropdown) panels.navigate(event)
            else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) panels.key("Enter")
            else if (event.key === Qt.Key_Tab) panels.key("Tab")
            return
        }
        if (loading && !editingAddress && !finding && event.key===Qt.Key_Escape) {
            stopLoading()
            event.accepted=true
            return
        }
        if (!ready || editingAddress) return
        const ctrl=!!(event.modifiers & Qt.ControlModifier)
        if (event.key===Qt.Key_F5 || (ctrl && event.key===Qt.Key_R)) action("reload")
        else if (ctrl && event.key===Qt.Key_F) showFind()
        else if (event.key===Qt.Key_F3 || (ctrl && event.key===Qt.Key_G)) {
            if(!finding)showFind()
            else finder.run((event.modifiers&Qt.ShiftModifier)?-1:1)
        }
        else if (finding && event.key===Qt.Key_Escape) hideFind()
        else if (ctrl && [Qt.Key_Plus,Qt.Key_Equal,Qt.Key_Minus,Qt.Key_0].includes(event.key))
            changeZoom(event.key===Qt.Key_0?0:event.key===Qt.Key_Minus?-1:1)
        else if (ctrl && event.key===Qt.Key_B && !(event.modifiers&Qt.ShiftModifier)) panels.load("bookmarks")
        else if (ctrl && event.key===Qt.Key_O && (event.modifiers&Qt.ShiftModifier)) panels.load("bookmarks")
        else if (ctrl && event.key===Qt.Key_T) action("newTab")
        else if (ctrl && event.key===Qt.Key_W) {if(tabs>1)action("closeTab");else close()}
        else if (ctrl && event.key===Qt.Key_P && (event.modifiers & Qt.ShiftModifier)) action("privateTab")
        else if (ctrl && event.key===Qt.Key_P) panels.open("print")
        else if (ctrl && event.key===Qt.Key_H) panels.load("history")
        else if (ctrl && event.key===Qt.Key_J) panels.load("downloads")
        else if (ctrl && event.key===Qt.Key_B && (event.modifiers & Qt.ShiftModifier)) panels.load("setBar",options.bar?"off":"on")
        else if (event.key === Qt.Key_F11) setReading(!reading)
        else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_D) panels.bookmark()
        else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_L && !reading) edit()
        else if (event.key === Qt.Key_Escape) {
            if (reading) setReading(false)
            else if (keyboardOpen) keyboardOpen = false
            else key("Esc")
        } else {
            let k = ""
            switch(event.key) {
            case Qt.Key_Backspace: k="Backspace"; break
            case Qt.Key_Return: case Qt.Key_Enter: k="Enter"; break
            case Qt.Key_Tab: k="Tab"; break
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
        onTriggered: { root.problem = "Startup is taking longer than expected. Close and reopen Pallida to retry."; if (!root.loading) root.status = "" }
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
            visible: root.editingAddress
            anchors.horizontalCenter:parent.horizontalCenter
            y:navigation.strip+5*root.u
            spacing: 8 * root.u
            Tool { visible:root.privateMode; title:"Private Browsing"; icon:"private"; selected:true; color:"#5b3288"; enabled:false; opacity:1 }
            Tool { label: "Cancel"; width: 80 * root.u; onTapped: root.endEdit(false) }
            Rectangle {
                width: root.width - (root.privateMode?238:180) * root.u
                height: 47 * root.u
                radius: 6 * root.u
                border.width: 1.5 * root.u
                border.color: "#191919"
                Text {
                    visible: !input.text
                    anchors.left:parent.left; anchors.leftMargin:10*root.u; anchors.verticalCenter:parent.verticalCenter
                    width:parent.width-20*root.u; elide:Text.ElideRight
                    text:"Search with "+root.provider+" or enter address"
                    font.family:"Noto Sans";font.pixelSize:17*root.u;color:"#595959"
                }
                TextInput {
                    id: input
                    objectName:"addressInput"
                    anchors.fill: parent
                    anchors.margins: 7 * root.u
                    maximumLength: 2048
                    font.family: "Noto Sans"
                    font.pixelSize: 19 * root.u
                    clip: true
                    verticalAlignment: TextInput.AlignVCenter
                    selectByMouse: false
                    PenInput {
                        anchors.fill: parent
                        guard: root
                        onGesture: start => input.cursorPosition = input.positionAt(start.x, start.y)
                    }
                    Keys.onReturnPressed: root.endEdit(true)
                    Keys.onEnterPressed: root.endEdit(true)
                    onAccepted: root.endEdit(true)
                    Keys.onEscapePressed: root.endEdit(false)
                }
            }
            Tool { label: "Go"; selected: true; width: 60*root.u; onTapped: root.endEdit(true) }
        }
        Rectangle { width: parent.width; height: Math.max(1,root.u); anchors.bottom: parent.bottom; color: "#555555" }
    }
    Item {
        id: page
        anchors.top: toolbar.bottom
        anchors.bottom: finder.top
        width: root.width
        clip: true
        Image {
            id: display
            anchors.fill: parent
            cache: false
            smooth: true
            onStatusChanged: if (status === Image.Error) {
                root.problem = "Page image unavailable. Choose Redraw in the menu."
                problemTimer.restart()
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
            Text { visible:root.ready; anchors.horizontalCenter:parent.horizontalCenter; text:"Tap the address bar to search or open a page."; font.family:"Noto Sans"; font.pixelSize:18*root.u }
        }
        PenInput {
            anchors.fill: parent
            guard: root
            enabled: root.ready && !root.fatal && !panels.visible
            allowDrag: true
            holdMenu: !root.reading && !root.editingAddress
            onGesture: (start, end, heldDown) => {
                if (root.editingAddress) { root.endEdit(false); return }
                openingLink.stop()
                root.forceActiveFocus()
                const dx = end.x - start.x, dy = end.y - start.y
                if (Math.max(Math.abs(dx), Math.abs(dy)) < 14 * root.u) {
                    if (heldDown && root.reading) { root.setReading(false); return }
                    if (heldDown) {
                        panels.contextAt(start.x/width,start.y/height)
                        return
                    }
                    root.tappedPage = true
                    root.request({op:"tap",x:start.x/width,y:start.y/height})
                } else if (Math.abs(dx) > Math.abs(dy)) root.key(dx < 0 ? "Right" : "Left")
                else root.request({op:"scroll",x:start.x/width,y:start.y/height,
                                   delta:Math.round(-dy/height*root.pageHeight*1.5)})
            }
            WheelHandler {
                target: null
                enabled: !root.palmBlocked && !panels.visible
                onWheel: wheel => root.request({op:"scroll",x:wheel.x/page.width,y:wheel.y/page.height,delta:-wheel.angleDelta.y})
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
            height: notice.implicitHeight + 32*root.u
            radius: 8*root.u
            Text {
                id: notice; anchors.centerIn: parent
                width: parent.width - 32 * root.u
                color: "white"; font.family: "Noto Sans"; font.pixelSize: 18*root.u
                wrapMode: Text.WordWrap; text: root.problem; textFormat: Text.PlainText
                horizontalAlignment: Text.AlignHCenter
            }
            PenInput { anchors.fill: parent; guard: root; onGesture: if (!root.fatal) root.problem="" }
        }
    }
    FindBar {
        id:finder; shell:root
        anchors.bottom:keys.top; width:root.width
        visible:root.finding; enabled:!panels.visible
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
}
