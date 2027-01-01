// SPDX-License-Identifier: MPL-2.0
import QtQuick

// Own the complete touch sequence, including the first finger before a
// pinch and the remaining finger after it. Mouse and Marker stay separate.
MultiPointTouchArea {
    id: touch
    required property var shell
    required property var surface
    mouseEnabled:false
    property int contacts:0
    property bool consumed:false
    property point start
    property double began:0
    property real span:0
    property point pivot
    property int initialZoom:100
    property int targetZoom:100
    readonly property bool preview:awaitingFrame.running || (span>0 && !consumed && targetZoom!==initialZoom)
    readonly property real factor:preview?targetZoom/initialZoom:1

    function cancel() {
        hold.stop()
        if (contacts && !consumed) surface.cancelled()
        consumed=true
        span=0
    }
    function reset() {
        awaitingFrame.stop()
        cancel()
        contacts=0
    }
    onEnabledChanged:if (!enabled) reset()
    onWidthChanged:if (contacts) cancel()
    onHeightChanged:if (contacts) cancel()
    Connections {
        target:touch.shell
        function onPalmBlockedChanged() { if (touch.shell.palmBlocked) touch.cancel() }
        function onDocumentKeyChanged() { touch.reset() }
        function onActiveTabChanged() { touch.reset() }
        function onZoomChanged() { touch.cancel() }
    }
    // Keep the preview on screen until the replacement frame arrives.
    // An error or an unchanged frame must not leave the page magnified.
    Timer {id:awaitingFrame;interval:3500}
    function frame(r) {
        if (r.error || (r.status==="page" && r.zoom===targetZoom)) awaitingFrame.stop()
    }
    Timer {
        id:hold
        interval:600
        onTriggered:{
            if (touch.contacts!==1 || touch.consumed || !touch.surface.holdMenu) return
            touch.cancel()
            touch.surface.gesture(touch.start,touch.start,true)
        }
    }
    onCanceled:reset()
    onPressed:points=>{
        if (!contacts) {
            consumed=shell.palmBlocked || awaitingFrame.running
            began=Date.now()
            start=Qt.point(points[0].x,points[0].y)
            if (!consumed) surface.dragStarted(start)
            if (!consumed && surface.holdMenu) hold.start()
        }
        contacts+=points.length
        if (contacts>1) {hold.stop();surface.cancelled()}
        if (contacts>2 || (contacts===2 && shell.editingAddress)) cancel()
    }
    onTouchUpdated:points=>{
        if (consumed || !contacts || points.length!==contacts) return
        const a=points[0]
        if (contacts===1) {
            if (Math.hypot(a.x-start.x,a.y-start.y)>10*shell.u) hold.stop()
            surface.tracking(Qt.point(a.x,a.y))
            return
        }
        const b=points[1]
        const distance=Math.hypot(a.x-b.x,a.y-b.y)
        if (!span) {
            if (distance<12*shell.u) return
            span=distance
            pivot=Qt.point((a.x+b.x)/2,(a.y+b.y)/2)
            initialZoom=shell.zoom
            targetZoom=initialZoom
            return
        }
        // Snap the preview to browser zoom stops. Only send one expensive
        // request to the engine when a finger lifts.
        const desired=initialZoom*distance/span
        let level=initialZoom
        for (const z of shell.zoomLevels)
            if (Math.abs(z-desired)<Math.abs(level-desired)) level=z
        targetZoom=level
    }
    onReleased:points=>{
        const count=contacts
        contacts=Math.max(0,contacts-points.length)
        hold.stop()
        if (consumed || shell.palmBlocked || !count) return
        if (count===2) {
            if (preview) {
                shell.forceActiveFocus()
                awaitingFrame.restart()
                shell.request({op:"zoom",value:"pinch",delta:targetZoom,
                               x:pivot.x/width,y:pivot.y/height})
            }
        } else if (count===1) {
            surface.gesture(start,Qt.point(points[0].x,points[0].y),!surface.holdMenu && Date.now()-began>600)
        }
        cancel()
    }
}
