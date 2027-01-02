// SPDX-License-Identifier: MPL-2.0
import QtQuick

Rectangle {
    id: key
    required property real unit
    required property var guard
    property string label
    property string icon
    property string title: label
    property bool framed: false
    property bool selected: false
    readonly property bool inverted: hit.pressed || selected
    signal tapped()
    signal held()
    function activateMenuItem() { tapped() }
    property bool holdMenu:false
    width: 50 * unit
    height: 48 * unit
    radius: 6 * unit
    color: inverted ? "#202020" : framed ? "#ffffff" : "transparent"
    opacity: enabled ? 1 : .45
    border.color: framed || activeFocus ? "#393939" : "transparent"
    border.width: activeFocus ? 2 * unit : Math.max(1, unit)
    activeFocusOnTab: false
    Text {
        anchors.centerIn: parent
        text: key.label
        font.family: "Noto Sans"
        font.pixelSize: (text.length > 3 ? 16 : 20) * key.unit
        font.weight: Font.Medium
        color: key.inverted ? "#ffffff" : "#171717"
        textFormat: Text.PlainText
    }
    // Display-independent line icons keep toolbar controls legible at e-ink sizes.
    Canvas {
        id: art
        visible: !!key.icon
        width: Math.round(27 * key.unit)
        height: width
        anchors.centerIn: parent
        property bool inverse: key.inverted
        property string symbol: key.icon
        onSymbolChanged: requestPaint()
        onInverseChanged: requestPaint()
        onVisibleChanged: if (visible) requestPaint()
        onPaint: {
            if (!visible) return
            const p = getContext("2d")
            p.reset()
            p.scale(width / 28, height / 28)
            p.strokeStyle = inverse ? "#ffffff" : "#171717"
            p.fillStyle = p.strokeStyle
            p.lineWidth = 2.25
            p.lineJoin = "round"
            p.lineCap = "round"
            function line(a) {
                p.beginPath()
                p.moveTo(a[0],a[1])
                for (let i=2;i<a.length;i+=2) p.lineTo(a[i],a[i+1])
                p.stroke()
            }
            switch (key.icon) {
            case "find":
                p.beginPath();p.arc(11.5,11.5,8,0,Math.PI*2);p.stroke();line([17.5,17.5,25,25]);break
            case "folder":line([2,7,2,5,11,5,14,8,26,8,26,23,2,23,2,7]);break
            case "copy":
                line([5,20,3,20,3,3,18,3,18,5]);p.strokeRect(9,9,15,16)
                line([13,14,20,14]);line([13,19,18,19]);break
            case "secure":
            case "insecure":
                line([14,2,24,6,24,13,22,18,18,23,14,26,10,23,6,18,4,13,4,6,14,2])
                if(key.icon==="secure") line([9,13,13,17,19,10])
                else {line([14,8,14,14]);line([14,18,14,18.5])}
                break
            case "new":line([4,14,24,14]);line([14,4,14,24]);break
            case "tabs":
                p.strokeRect(3,7,18,17);line([8,3,25,3,25,20]);break
            case "private":
                p.beginPath()
                p.moveTo(1,6); p.quadraticCurveTo(7,10,14,8);p.quadraticCurveTo(21,10,27,6)
                p.bezierCurveTo(27,20,23,24,14,19);p.bezierCurveTo(5,24,1,20,1,6)
                p.fill()
                p.fillStyle=inverse?"#5b3288":key.color
                p.beginPath();p.ellipse(5,12,7,4);p.ellipse(16,12,7,4);p.fill();break
            case "history":
                p.beginPath();p.arc(15,14,10,-2.65,Math.PI*.89);p.stroke()
                line([3,4,3,11,10,11]);line([15,8,15,14,20,17]);break
            case "downloads":line([14,3,14,18]);line([7,12,14,19,21,12]);line([4,20,4,25,24,25,24,20]);break
            case "print":
                line([7,9,7,3,21,3,21,9]);line([7,20,3,20,3,9,25,9,25,20,21,20])
                p.strokeRect(7,15,14,10);break
            case "quit":p.beginPath();p.arc(14,15,10,-.98,Math.PI+1);p.stroke();line([14,2,14,13]);break
            case "divider":line([14,3,14,25]);break
            case "space":line([3,9,3,19]);line([25,9,25,19]);line([8,14,20,14]);break
            case "developer":line([8,8,2,14,8,20]);line([20,8,26,14,20,20]);line([17,4,11,24]);break
            case "statusBar":p.strokeRect(3,5,22,18);line([3,17,25,17]);line([16,20,22,20]);break
            case "clock":p.beginPath();p.arc(14,14,11,0,Math.PI*2);p.stroke();line([14,7,14,14,19,17]);break
            case "layers":
                line([2,9,14,3,26,9,14,15,2,9]);line([2,14,14,20,26,14]);line([2,19,14,25,26,19]);break
            case "address":p.strokeRect(2,7,24,14);line([7,11,7,17]);break
            case "back": line([14,5,5,14,14,23]); line([6,14,24,14]); break
            case "forward": line([14,5,23,14,14,23]); line([22,14,4,14]); break
            case "loading":
                line([6,3,22,3,22,7,8,21,8,25,20,25,20,21,6,7,6,3])
                line([6,25,22,25]);break
            case "stop":line([5,5,23,23]);line([23,5,5,23]);break
            case "reload":
                p.beginPath(); p.arc(14,14,9.6,-.12,Math.PI*1.76); p.stroke()
                line([21.6,2,21.6,8,15,8]); break
            case "close": line([6,6,22,22]); line([22,6,6,22]); break
            case "menu":
                line([4,6,24,6]); line([4,14,24,14]); line([4,22,24,22]); break
            case "home":
                line([2,13,14,3,26,13]); line([6,10,6,24,12,24,12,17,16,17,16,24,22,24,22,10]); break
            case "star":
            case "starred":
                line([14,2,17.7,10,26,11,20,17,21.5,25,14,21,6.5,25,8,17,2,11,10.3,10,14,2])
                if (key.icon === "starred") p.fill()
                break
            case "full":
                line([4,11,4,4,11,4]); line([17,4,24,4,24,11]); line([24,17,24,24,17,24]); line([11,24,4,24,4,17]); break
            case "imageQuality":
                p.strokeRect(3,5,22,18)
                p.beginPath(); p.arc(10,11,2,0,2*Math.PI); p.stroke()
                line([3,20,9,16,13,19,19,12,25,18]); break
            case "resolution":
                p.strokeRect(4,4,20,20)
                for (let i=1;i<=2;i++) {
                    const t = 4 + i*20/3
                    line([4,t,24,t]); line([t,4,t,24])
                }
                break
            case "key":
                p.beginPath(); p.arc(9,10,6.5,0,Math.PI*2); p.stroke()
                line([14,15,24,25,26,23,24,21,26,19,23,16,21,18,16,13]); break
            case "info":
                p.beginPath(); p.arc(14,14,11,0,Math.PI*2); p.stroke()
                line([14,12,14,20]); line([14,7,14,8]); break
            case "settings":
            case "options":
                line([4,7,9,7]); line([14,7,24,7]); line([4,20,15,20]); line([20,20,24,20])
                p.beginPath(); p.arc(11.5,7,2.5,0,Math.PI*2); p.stroke()
                p.beginPath(); p.arc(17.5,20,2.5,0,Math.PI*2); p.stroke()
                break
            case "keyboard":
                p.strokeRect(1.5,5.5,25,17)
                for (let x=5;x<25;x+=4.5) for (let y=9;y<16;y+=4.5) p.fillRect(x-1,y,2,2)
                line([9,19,19,19]); break
            case "bookmarks":
            case "book":
                line([14,7,10,5,2,5,2,22,10,22,14,24,18,22,26,22,26,5,18,5,14,7,14,24])
                break
            }
        }
    }
    PenInput { id: hit; guard: key.guard; holdMenu:key.holdMenu; anchors.fill: parent; onGesture: (start,end,heldDown)=> { if(heldDown && key.holdMenu) key.held(); else key.tapped() } }
}
