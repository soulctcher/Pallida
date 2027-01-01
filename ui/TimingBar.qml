// SPDX-License-Identifier: MPL-2.0
import QtQuick

Rectangle {
    id: bar
    required property var shell
    required property var pageImage
    readonly property real u: Math.min(shell.u, width/535)
    readonly property bool enabledLog: !!shell.options.developer
    readonly property double opened: Date.now()
    property var events: []
    property var result: null
    property int lastSerial: 0
    property var pending: null
    property var candidate: null
    property bool full:false
    property bool armed: false
    property double decoded: 0

    // Only fixed event names and elapsed times, never page text or URLs.
    function note(label) {
        if (!enabledLog || shell.privateMode) return
        events = [{ms:Math.max(0,Date.now()-opened),label:label}].concat(events.slice(0,59))
    }
    onEnabledLogChanged: if (!enabledLog) events = []
    function reset() {
        fallback.stop()
        quiet.stop()
        limit.stop()
        armed=false
        pending=null
        candidate=null
        result=null
    }
    function page(r) {
        if (r.private || r.loading || !r.address || shell.awaitingNavigation) {
            reset()
            return
        }
        const t=r.timing
        if (!t || t.serial<=lastSerial || t.loaded<t.started || t.started<=0) return
        if (pending && t.serial===pending.serial) {
            // An unchanged capture is not another paint.
            if (!r.image && t.loaded===pending.loaded) return
            fallback.stop()
            quiet.stop()
            armed=false
        } else {
            reset()
            limit.start()
            full=shell.reading
        }
        pending=t
        // Local JPEGs normally decode synchronously. Also cover asynchronous
        // loaders and unchanged frames for which no new file was sent.
        if (pageImage.status===Image.Ready) imageReady()
        else if (pageImage.status===Image.Error) reset()
    }
    function imageReady() {
        if (!pending || fallback.running) return
        decoded=Date.now()
        fallback.restart()
    }
    function presented(now, readyOnly) {
        const t=pending
        if (!t) return
        fallback.stop()
        armed=false
        if (shell.privateMode || shell.loading || now<t.loaded || now-t.started>3600000) {
            reset()
            return
        }
        candidate={load:t.loaded-t.started,render:now-t.started,readyOnly:readyOnly}
        // Existing browser paint events catch delayed fonts and images. Use
        // the last changed frame, never add the quiet interval to its time.
        quiet.restart()
    }
    function finish() {
        if (!candidate || !pending) return
        const sample=candidate, serial=pending.serial
        const kind=pending.route?"In-page navigation":"Page loaded"
        reset()
        lastSerial=serial
        result=sample
        if (enabledLog) {
            note(kind+"  ·  "+duration(result.render)+(result.readyOnly?" (image ready)":""))
            shell.request({op:"recordTiming",serial:serial,delta:result.render,
                           value:result.readyOnly?"ready":"presented",full:full})
        }
    }
    Timer {id:quiet;interval:900;onTriggered:bar.finish()}
    Timer {
        id:limit;interval:3000
        onTriggered:{
            if (fallback.running) bar.presented(bar.decoded,true)
            bar.finish()
        }
    }
    Connections {
        target:bar.pending?bar.shell:null
        function onRequest(cmd) {
            // A user action ends the observation. Do not count a subsequent
            // scroll, resize or zoom as part of the page's render time.
            if (["tap","scroll","key","size","zoom","paint","timingLog","go","visit",
                 "home","search","reload","back","forward","setDisplay"].includes(cmd.op)) bar.finish()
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
        return ms<1000 ? ms+" ms" : (ms/1000).toFixed(2)+" s"
    }
    objectName:"statusBar"
    visible: !!shell.options.statusBar && !shell.reading && !shell.keyboardOpen
    height: visible ? Math.round(33*u) : 0
    color:"#efefeb"
    Rectangle {width:parent.width;height:Math.max(1,bar.u);color:"#666660"}
    component Value:Text {
        font.family:"Noto Sans"
        font.pixelSize:15*bar.u
        font.weight:Font.Medium
        color:"#242420"
        textFormat:Text.PlainText
        anchors.verticalCenter:parent.verticalCenter
    }
    Value {
        x:14*bar.u
        width:Math.max(0,values.x-x-8*bar.u)
        elide:Text.ElideRight
        text:bar.shell.fatal?"Stopped":bar.shell.pageBusy?bar.shell.navigationText:
             !bar.shell.ready?"Starting…":bar.shell.privateMode?"Private Browsing":
             bar.pending?"Rendering…":"Ready"
    }
    Row {
        id:values
        height:parent.height
        anchors.right:parent.right
        anchors.rightMargin:14*bar.u
        spacing:24*bar.u
        visible:!bar.shell.privateMode && !bar.shell.pageBusy
        Value {
            objectName:"loadTimer"
            visible:bar.shell.options.showLoad!==false
            text:"Load  "+(bar.result?bar.duration(bar.result.load):
                           bar.pending?bar.duration(bar.pending.loaded-bar.pending.started):"—")
        }
        Value {
            objectName:"renderTimer"
            visible:bar.shell.options.showRender!==false
            text:(bar.result?.readyOnly?"Ready  ":"Render  ")+(bar.result?bar.duration(bar.result.render):"—")
        }
    }
}
