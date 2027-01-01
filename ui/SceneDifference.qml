// SPDX-License-Identifier: MPL-2.0
import QtQuick

// On demand only. Compare two actual renders at a bounded size in memory.
// The output is inverted so matching areas stay white on electronic paper.
Item {
    id: diff
    required property var page
    required property var reference
    required property string frame
    property var grab: null
    property bool failed: false
    property int generation: 0
    function refresh() {
        generation++
        grab = null
        failed = false
        debounce.restart()
    }
    onFrameChanged:refresh()
    onWidthChanged:refresh()
    onHeightChanged:refresh()
    Component.onCompleted:refresh()
    Timer {
        id:debounce
        interval:80
        onTriggered:{
            const id=diff.generation
            if (!diff.page || !diff.page.grabToImage(result=>{
                if (diff && diff.generation===id) diff.grab=result
            },Qt.size(Math.round(map.width),Math.round(map.height)))) diff.failed=true
        }
    }
    Image {
        id: original
        visible:false
        source:diff.reference ? diff.reference.source : ""
        onStatusChanged:if (status===Image.Ready) map.requestPaint()
    }
    Image {
        id: snapshot
        visible:false
        source:diff.grab?diff.grab.url:""
        onStatusChanged:{
            if (status===Image.Ready) map.requestPaint()
            if (status===Image.Error) diff.failed=true
        }
    }
    Canvas {
        id:map
        objectName:"sceneDifference"
        readonly property real ratio:Math.min(1,1000/Math.max(diff.width,diff.height))
        width:Math.max(1,Math.round(diff.width*ratio))
        height:Math.max(1,Math.round(diff.height*ratio))
        transform:Scale {xScale:diff.width/map.width;yScale:diff.height/map.height}
        visible:snapshot.status===Image.Ready && original.status===Image.Ready && !!diff.grab
        onPaint:{
            if (!visible || !diff.reference) return
            const c=getContext("2d")
            c.globalCompositeOperation="source-over"
            c.drawImage(original,0,0,width,height)
            c.globalCompositeOperation="qt-difference"
            c.drawImage(snapshot,0,0,width,height)
            c.fillStyle="white"
            c.fillRect(0,0,width,height)
            c.globalCompositeOperation="source-over"
        }
    }
    Text {
        visible:!map.visible
        anchors.centerIn:parent
        font.family:"Noto Sans"
        font.pixelSize:Math.min(38,diff.width/24)
        text:diff.failed?"Comparison unavailable":"Comparing…"
        Rectangle {z:-1;anchors.fill:parent;anchors.margins:-8;color:"white"}
    }
}
