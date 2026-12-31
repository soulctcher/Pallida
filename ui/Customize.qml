// SPDX-License-Identifier: MPL-2.0
import QtQuick

Rectangle {
    id: editor
    required property var shell
    required property var panes
    readonly property real u: Math.min(shell.u,width/610,height/635)
    property var tools: shell.options.layout.split(",")
    readonly property var available: Object.keys(shell.labels).filter(k=> k==="space" || k==="divider" || !tools.includes(k))
    property string held: ""
    property int from: -1
    property point pointer
    readonly property point local: strip.mapFromItem(editor,pointer)
    readonly property bool inStrip: held!=="" && local.y>=-20*u && local.y<strip.height+24*u
                                       && local.x>=-10*u && local.x<=strip.width+10*u
    readonly property int insertAt: Math.min(tools.length,Math.max(0,Math.round((local.x-row.x)/cell)))
    readonly property real cell: Math.min(80*u,(strip.width-18*u)/tools.length)
    color:"#f8f8f5"

    function resetDrag() { held=""; from=-1 }
    function editTool(symbol, index, delta) {
        const draft = tools.slice()
        let next = index + delta
        panes.alert = ""
        if (index < 0) {
            if (delta) return
            if (draft.length >= 11) { panes.alert="Remove an item to make room."; return }
            next = draft.length
            draft.push(symbol)
        } else if (delta) {
            if (next < 0 || next >= draft.length) return
            draft.splice(index, 1)
            draft.splice(next, 0, symbol)
        } else {
            if (symbol === "address") { panes.alert="The address field stays on the toolbar."; return }
            draft.splice(index, 1)
            next = Math.min(index, draft.length-1)
        }
        tools = draft
        panes.highlight(installed.itemAt(next))
    }
    function drop() {
        let draft=tools.slice()
        if (inStrip) {
            if (from<0 && draft.length>=11) {panes.alert="Remove an item to make room.";resetDrag();return}
            const to=insertAt-(from>=0&&from<insertAt?1:0)
            if (from>=0) draft.splice(from,1)
            draft.splice(to,0,held)
        } else if (from>=0 && held!=="address" && pointer.y>=tray.y && pointer.y<tray.y+tray.height) {
            draft.splice(from,1)
        }
        resetDrag()
        tools=draft
    }
    component Label: Text {
        font.family:"Noto Sans"; font.pixelSize:16*editor.u
        color:"#202020"; textFormat:Text.PlainText; wrapMode:Text.Wrap
    }
    component DragTool: Item {
        id:tile
        required property string symbol
        property int sourceIndex:-1
        function moveTool(delta) { editor.editTool(symbol, sourceIndex, delta) }
        function activateMenuItem() { moveTool(0) }
        ControlKey {
            anchors.horizontalCenter:parent.horizontalCenter
            unit:editor.u; guard:editor.shell; enabled:false
            title:editor.shell.labels[tile.symbol]; icon:tile.symbol
            width:Math.min(52*editor.u,tile.width)
            opacity:editor.from===tile.sourceIndex && editor.held===tile.symbol ? .42 : 1
        }
        Label {
            visible: tile.sourceIndex<0
            y:48*editor.u; width:parent.width; horizontalAlignment:Text.AlignHCenter
            text:editor.shell.labels[tile.symbol]
            font.pixelSize:14*editor.u
        }
        PenInput {
            anchors.fill:parent; guard:editor.shell; allowDrag:true
            function track(point) {
                editor.from=tile.sourceIndex
                editor.held=tile.symbol
                editor.pointer=mapToItem(editor,point)
                editor.panes.alert=""
            }
            onTracking: pos=>track(pos)
            onCancelled:editor.resetDrag()
            onGesture:(start,end)=>{
                track(end)
                editor.drop()
            }
        }
    }
    PenInput { anchors.fill:parent;guard:editor.shell }
    Label {
        x:24*editor.u; y:22*editor.u
        text:"Customize Toolbar";font.weight:Font.DemiBold;font.pixelSize:26*editor.u
    }
    Label {
        x:24*editor.u; y:68*editor.u; width:parent.width-48*editor.u
        text:editor.panes.keyboardMode
            ? "Press Enter to add or remove a tool. Shift + Left or Right moves it along the toolbar. The address field stays on the toolbar."
            : "Drag items into the toolbar or move them down to remove them. The address field stays on the toolbar."
    }
    Rectangle {
        id:strip
        x:20*editor.u;y:137*editor.u;width:parent.width-40*editor.u;height:74*editor.u
        color:"#ffffff";radius:5*editor.u
        border.color:"#222222";border.width:(editor.inStrip?3:1)*editor.u
        Row {
            id:row
            anchors.centerIn:parent
            Repeater {
                id:installed
                model:editor.tools
                DragTool {
                    required property int index
                    required property string modelData
                    sourceIndex:index;symbol:modelData
                    width:editor.cell;height:48*editor.u
                }
            }
        }
        Rectangle {
            visible:editor.inStrip
            x:row.x+editor.insertAt*editor.cell-1.5*editor.u; y:9*editor.u
            width:3*editor.u; height:parent.height-18*editor.u; color:"#131313"
        }
    }
    Rectangle {
        id:tray
        x:20*editor.u;y:strip.y+strip.height+35*editor.u
        width:strip.width;height:bottom.y-y-48*editor.u
        color:editor.from>=0 && !editor.inStrip && editor.held!=="address"?"#deded9":"#edede9"
        radius:6*editor.u
        Label { x:16*editor.u;y:14*editor.u;text:"Available tools";font.weight:Font.DemiBold }
        Grid {
            columns:5;y:59*editor.u;width:parent.width
            Repeater {
                model:editor.available
                DragTool {
                    required property string modelData
                    symbol:modelData; width:tray.width/5
                    height:Math.min(100*editor.u,(tray.height-58*editor.u)/Math.ceil(editor.available.length/5))
                }
            }
        }
    }
    Label {
        anchors.horizontalCenter:parent.horizontalCenter
        anchors.bottom:bottom.top; anchors.bottomMargin:12*editor.u
        text:editor.panes.busy?"Saving…":editor.panes.alert
    }
    Row {
        id:bottom
        anchors.horizontalCenter:parent.horizontalCenter
        anchors.bottom:parent.bottom; anchors.bottomMargin:22*editor.u
        spacing:12*editor.u; enabled:!editor.panes.busy
        ControlKey { unit:editor.u;guard:editor.shell;framed:true;width:192*editor.u;label:"Restore Defaults";onTapped:editor.tools=editor.shell.defaultLayout.split(",") }
        ControlKey { unit:editor.u;guard:editor.shell;framed:true;width:142*editor.u;label:"Cancel";onTapped:editor.panes.back() }
        ControlKey { unit:editor.u;guard:editor.shell;selected:!editor.panes.keyboardMode;width:142*editor.u;label:"Done";onTapped:editor.panes.load("saveLayout",editor.tools.join(",")) }
    }
    ControlKey {
        visible:!!editor.held
        enabled:false;opacity:1;selected:true
        unit:editor.u;guard:editor.shell;icon:editor.held
        x:editor.pointer.x-width/2; y:editor.pointer.y-height/2
    }
}
