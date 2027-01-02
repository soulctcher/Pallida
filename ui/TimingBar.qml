// SPDX-License-Identifier: MPL-2.0
import QtQuick

Rectangle {
    id: bar
    required property var shell
    required property var pageImage
    readonly property real u: Math.min(shell.u, width/535)
    readonly property bool showClock: shell.options.clock!=="off"
    readonly property real unit: Math.min(u, width/(showTimes && showPercentages ? (showClock?906:802) : 690))
    readonly property bool enabledLog: !!shell.options.developer
    readonly property double opened: Date.now()
    property var events: []
    property var result: null
    property int lastSerial: 0
    property var pending: null
    property var candidate: null
    property bool waitingForImage: false
    property bool full:false
    property bool armed: false
    property double decoded: 0

    // Only fixed event names and elapsed times, never page text or URLs.
    function note(label) {
        if (!enabledLog || shell.privateMode) return
        events = [{ms:Math.max(0,Date.now()-opened),label:label}].concat(events.slice(0,59))
    }
    onEnabledLogChanged: if (!enabledLog) {
        events=[]
        reset()
    }
    function reset() {
        fallback.stop()
        quiet.stop()
        limit.stop()
        armed=false
        waitingForImage=false
        pending=null
        candidate=null
        result=null
    }
    function page(r) {
        const t=r.timing
        if (!enabledLog) {
            if (t) lastSerial=Math.max(lastSerial,t.serial)
            return
        }
        if (r.private || r.sceneIssue || !r.address || shell.awaitingNavigation) {
            reset()
            return
        }
        // A later network response may make no visible change. Retain the
        // actual presentation from the loading phase in that case.
        if (r.loading) {
            if (pending || result) reset()
            if (r.scene) {watchImage();imageReady()}
            else if (r.image) watchImage()
            return
        }
        if (!t) { reset(); return }
        if (t.serial<=lastSerial || t.loaded<t.started || t.started<=0) return
        if (!pending || pending.serial!==t.serial) {
            if (pending || result) reset()
            limit.start()
            full=shell.reading
        }
        pending=t
        if (r.scene) {watchImage();imageReady()}
        else if (r.image) watchImage()
        else if (candidate && !quiet.running && !fallback.running && !waitingForImage)
            quiet.start()
    }
    function watchImage() {
        fallback.stop()
        quiet.stop()
        armed=false
        waitingForImage=true
        if (pageImage.status===Image.Ready) imageReady()
        else if (pageImage.status===Image.Error) reset()
    }
    function imageReady() {
        if (!waitingForImage) return
        waitingForImage=false
        decoded=Date.now()
        fallback.restart()
    }
    function presented(now, readyOnly) {
        fallback.stop()
        armed=false
        if (!enabledLog || shell.privateMode) {
            reset()
            return
        }
        candidate={at:now,readyOnly:readyOnly}
        // Existing browser paint events catch delayed fonts and images. Use
        // the last changed frame, never add the quiet interval to its time.
        if (pending) quiet.restart()
    }
    function finish() {
        if (!candidate || !pending || waitingForImage || fallback.running) return
        const t=pending, end=candidate.at, serial=t.serial
        if (end<t.started || end-t.started>3600000) { reset(); return }
        // Include both intervals without counting their overlap twice.
        // A first paint can precede a route request and a nonvisual
        // response can arrive after the last changed frame.
        const painted=t.drawn>0 && t.drawn<=end
        const start=painted?Math.min(t.started,t.drawn):t.started
        const sample={load:t.loaded-t.started,loadFallback:!!t.loadFallback,
                      render:painted ? end-t.drawn : null,
                      total:Math.max(end,t.loaded)-start,readyOnly:candidate.readyOnly}
        const kind=pending.route?"In-page navigation":"Page loaded"
        reset()
        lastSerial=serial
        result=sample
        if (enabledLog) {
            note(kind+"  ·  Total "+duration(result.total)+(result.readyOnly?" (image ready)":""))
            shell.request({op:"recordTiming",serial:serial,delta:end-t.started,
                           value:result.readyOnly?"ready":"presented",full:full})
        }
    }
    Timer {id:quiet;interval:900;onTriggered:bar.finish()}
    Timer {
        id:limit;interval:3000
        onTriggered:{
            if (fallback.running) bar.presented(bar.decoded,true)
            bar.finish()
            if (bar.pending) bar.reset()
        }
    }
    Connections {
        target:bar.pending?bar.shell:null
        function onRequest(cmd) {
            // A user action ends the observation. Do not count a subsequent
            // scroll, resize or zoom as part of the page's render time.
            if (["tap","scroll","pan","key","size","zoom","paint","timingLog","go","visit",
                 "home","search","reload","back","forward","setDisplay","setJPEGQuality","setRenderPercent","setRenderer"].includes(cmd.op)) bar.finish()
        }
    }
    // Only a swap that follows this frame's Qt Quick synchronization counts.
    // A redirected surface may never emit frameSwapped. In that case report
    // image readiness explicitly, without including the timeout in the value.
    Connections {
        target: fallback.running ? bar.Window.window : null
        function onAfterAnimating() { bar.armed=true }
        function onFrameSwapped() { if (bar.armed) bar.presented(Date.now(),false) }
    }
    Timer {
        id:fallback
        interval:500
        onTriggered:bar.presented(bar.decoded,true)
    }
    function duration(ms) {
        if (ms===null || ms===undefined) return "—"
        return ms<1000 ? ms+" ms" : (ms/1000).toFixed(2)+" s"
    }
    objectName:"statusBar"
    visible: !!shell.options.statusBar && !shell.reading && !shell.keyboardOpen
    height: visible ? Math.round(33*u) : 0
    color:"#efefeb"
    Rectangle {width:parent.width;height:Math.max(1,bar.u);color:"#666660"}
    component Value:Text {
        font.family:"Noto Sans"
        font.pixelSize:bar.showPercentages||bar.showTimes?(bar.result?.total>=100000?12.5:14)*bar.unit:15*bar.u
        font.weight:Font.Medium
        color:"#242420"
        textFormat:Text.PlainText
        anchors.verticalCenter:parent.verticalCenter
    }
    component Divider: Rectangle {
        width: Math.max(1,Math.round(bar.unit))
        height: parent.height * .6
        anchors.verticalCenter: parent.verticalCenter
        color:"#8b8b84"
    }
    // Keep the local time current with one repaint per minute, and none
    // while the status bar is hidden.
    function clockText(now) {
        return Qt.formatTime(now,shell.options.clock==="24h"?"HH:mm":"h:mm AP")
    }
    Value {
        id:clock
        objectName:"statusClock"
        visible:bar.showClock
        property date now:new Date()
        x:12*bar.unit
        text:bar.clockText(now)
        font.weight:Font.DemiBold
        Timer {
            running:clock.visible
            repeat:true
            triggeredOnStart:true
            interval:60000-clock.now.getSeconds()*1000-clock.now.getMilliseconds()+20
            onTriggered:clock.now=new Date()
        }
    }
    Divider {
        id:clockLine
        objectName:"clockDivider"
        visible:bar.showClock
        x:clock.x+clock.width+12*bar.unit
    }
    Value {
        objectName:"pageActivity"
        x:(bar.showClock?clockLine.x+clockLine.width:0)+12*bar.unit
        width:Math.max(0,metrics.x-x-8*bar.unit)
        elide:Text.ElideRight
        text:bar.shell.fatal?"Stopped":bar.shell.pageBusy?bar.shell.navigationText:
             !bar.shell.ready?"Starting…":bar.shell.privateMode?"Private Browsing":
             bar.shell.nativeBlocked && bar.shell.sceneIssue?"Page unavailable":
             bar.shell.scene?.partial?"Page incomplete":
             bar.pending || bar.shell.nativeBlocked?"Rendering…":"Ready"
    }
    readonly property bool showTimes: enabledLog && !shell.privateMode && !shell.pageBusy &&
        (!!shell.options.showLoad || !!shell.options.showRender || !!shell.options.showTotal)
    readonly property bool showPercentages: enabledLog &&
        (!!shell.options.showQuality || !!shell.options.showResolution || !!shell.options.showZoom)
    Rectangle {
        id:metrics
        objectName:"displayPercentages"
        visible:bar.showPercentages
        enabled:bar.shell.ready && !bar.shell.fatal && !bar.shell.panel
        width:visible ? summary.width+26*bar.unit : 0
        height:parent.height
        anchors.right:bar.showTimes?values.left:parent.right
        color:hit.pressed?"#dadad6":"transparent"
        Divider { objectName:"activityDivider" }
        Row {
            id:summary
            height:parent.height;anchors.horizontalCenter:parent.horizontalCenter
            spacing:13*bar.unit
            Value { objectName:"jpegPercent";visible:!!bar.shell.options.showQuality;text:"JPG "+bar.shell.jpegQuality+"%" }
            Value {
                objectName:"renderPercent"
                visible:!!bar.shell.options.showResolution
                // Use the decoded frame. At fractional zoom the browser
                // can round dimensions differently from the requested size.
                readonly property size pixels:bar.pageImage.sourceSize
                text:"Render "+bar.shell.renderPercent+"%"+(bar.shell.scene ?
                     " ("+bar.shell.scene.w+"×"+bar.shell.scene.h+")" : bar.pageImage.status===Image.Ready &&
                     pixels.width>0 && pixels.height>0 ? " ("+pixels.width+"×"+pixels.height+")" : "")
            }
            Value { objectName:"zoomPercent";visible:!!bar.shell.options.showZoom;text:"Zoom "+bar.shell.zoom+"%" }
        }
        PenInput {id:hit;guard:bar.shell;anchors.fill:parent;onGesture:bar.shell.showDisplayMenu()}
    }
    Divider { objectName:"timingDivider";visible:bar.showTimes;anchors.right:values.left }
    Row {
        id:values
        height:parent.height
        anchors.right:parent.right
        anchors.rightMargin:12*bar.unit
        leftPadding:12*bar.unit
        spacing:13*bar.unit
        visible:bar.showTimes
        Value {
            objectName:"loadTimer"
            visible:!!bar.shell.options.showLoad
            text:"Load  "+((bar.result||bar.pending)?.loadFallback?"~":"")+
                 (bar.pending?bar.duration(bar.pending.loaded-bar.pending.started):bar.duration(bar.result?.load))
        }
        Value {
            objectName:"renderTimer"
            visible:!!bar.shell.options.showRender
            text:"Render  "+bar.duration(bar.result?.render)+(bar.result?.readyOnly && bar.result.render!==null?"*":"")
        }
        Value {
            objectName:"totalTimer"
            visible:!!bar.shell.options.showTotal
            text:"Total  "+bar.duration(bar.result?.total)+(bar.result?.readyOnly?"*":"")
        }
    }
}
