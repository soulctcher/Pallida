// SPDX-License-Identifier: MPL-2.0
import QtQuick

Rectangle {
    id: popup
    required property var shell
    required property var input
    required property real available
    readonly property real u: shell.u
    property string typed: ""
    property string completion: ""
    property int revision: 0
    property int current: -1
    property var matches: []
    readonly property string term: typed.trim()
    readonly property bool history: !shell.privateMode && shell.options.suggestHistory !== false
    readonly property bool bookmarks: shell.options.suggestBookmarks !== false
    readonly property bool search: shell.options.addressSearch !== false
    readonly property bool offerSearch: search && term.length > 0 && !/[:@\\/?#]/.test(term)
    readonly property int capacity: Math.max(1,Math.floor((available-6*u)/(57*u)))
    readonly property var rows: {
        const items = matches.slice(0, Math.max(0,capacity-(offerSearch?1:0)))
        if (offerSearch) items.push({state:"search",title:"Search with "+shell.provider,caption:term})
        return items
    }
    readonly property bool completing: !!completion && input.text===completion &&
        input.selectionStart===typed.length && input.selectionEnd===completion.length
    readonly property string preview: rows[current]?.caption || ""

    visible: shell.editingAddress && !shell.panel && rows.length>0
    height: column.height+6*u
    color:"#fafaf8"
    border.color:"#22221e"
    border.width:Math.max(1,1.5*u)
    radius:6*u

    function reset() {
        lookup.stop()
        revision++
        current=-1
        matches=[]
        typed=""
        completion=""
    }
    function changed() {
        // Removing the proposed suffix should leave exactly what was typed.
        const adding=input.text.length>typed.length
        reset()
        typed=input.text
        if (!term || term.length>128 || /[?#@]/.test(term) || (!history && !bookmarks)) return
        lookup.complete=adding
        lookup.restart()
    }
    Timer {
        id: lookup
        interval:150
        property bool complete:false
        onTriggered: if (popup.shell.editingAddress)
            popup.shell.request({op:"suggest",value:popup.term,delta:popup.revision})
    }
    function receive(reply) {
        if (reply.revision!==revision || !shell.editingAddress || !typed) return
        const pickedSearch=rows[current]?.state==="search"
        matches=(reply.panel?.items||[]).filter(item=>item.state==="history" ? history : bookmarks)
        if (pickedSearch) {current=rows.length-1;return}
        if (!lookup.complete || !matches.length || shell.options.autofillAddress===false ||
            input.text!==typed || input.selectionStart!==typed.length || input.preeditText ||
            /\s/.test(typed)) return
        const prefix=typed.replace(/^https:\/\//i,"")
        const address=matches[0].caption.replace(/^https:\/\//i,"")
        if (!prefix || !address.toLowerCase().startsWith(prefix.toLowerCase())) return
        // Complete an origin first. Only offer a path once the user starts it.
        const target=prefix.includes("/") ? address : address.split("/")[0]+"/"
        if (target.length<=prefix.length || typed.length+target.length-prefix.length>input.maximumLength) return
        if (prefix.includes("/") && !address.startsWith(prefix)) return
        completion=typed+target.slice(prefix.length)
        input.text=completion
        input.select(typed.length,completion.length)
    }
    function move(step) {
        if (!visible) return
        current=(current+1+step+rows.length+1)%(rows.length+1)-1
    }
    function choose(i) {
        const item=rows[i]
        if (!item) return
        const web=item.state==="search"
        const value=web?term:item.key
        shell.endEdit(false)
        shell.action(web?"search":"openSuggestion",value)
    }
    function accept() {
        if (current>=0 && current<rows.length) choose(current)
        else shell.endEdit(true)
    }
    function cancelCompletion() {
        if (!visible && !completing) {shell.endEdit(false);return}
        if (completing) input.text=typed
        reset()
    }
    function handles(event) {
        const mod=event.modifiers & ~Qt.KeypadModifier
        if (mod===Qt.ControlModifier && event.key===Qt.Key_L) return true
        if (mod && mod!==Qt.ShiftModifier) return false
        return [Qt.Key_Up,Qt.Key_Down,Qt.Key_Tab,Qt.Key_Backtab,Qt.Key_Return,Qt.Key_Enter,Qt.Key_Escape].includes(event.key)
    }
    function press(event) {
        if ([Qt.Key_Left,Qt.Key_Right,Qt.Key_Home,Qt.Key_End].includes(event.key)) current=-1
        if (!handles(event)) return
        event.accepted=true
        if (event.key===Qt.Key_L) {
            reset()
            input.selectAll()
        } else if (event.key===Qt.Key_Escape) {
            if (!event.isAutoRepeat) cancelCompletion()
        } else if (event.key===Qt.Key_Return || event.key===Qt.Key_Enter) {
            if (!event.isAutoRepeat) accept()
        } else {
            shell.keyboardOpen=false
            move(event.key===Qt.Key_Up || event.key===Qt.Key_Backtab ||
                (event.key===Qt.Key_Tab && event.modifiers & Qt.ShiftModifier) ? -1 : 1)
        }
    }

    Column {
        id:column
        x:3*popup.u; y:x; width:parent.width-2*x
        Repeater {
            model:popup.rows
            Rectangle {
                id:row
                required property var modelData
                required property int index
                readonly property bool highlighted:popup.current===index || tap.pressed
                readonly property string kind:modelData.state
                readonly property string label:modelData.title
                width:column.width; height:57*popup.u; radius:4*popup.u
                color:highlighted?"#202020":"transparent"
                ControlKey {
                    unit:popup.u;guard:popup.shell;enabled:false;opacity:1
                    width:44*popup.u;anchors.verticalCenter:parent.verticalCenter
                    icon:row.kind==="bookmark"?"starred":row.kind==="history"?"history":"find"
                    selected:row.highlighted
                }
                Column {
                    x:47*popup.u;width:row.width-x-source.width-21*popup.u
                    anchors.verticalCenter:parent.verticalCenter
                    Text {
                        width:parent.width;text:row.label;textFormat:Text.PlainText
                        font.family:"Noto Sans";font.pixelSize:17*popup.u;font.weight:Font.DemiBold
                        elide:Text.ElideRight;color:row.highlighted?"white":"#191916"
                    }
                    Text {
                        width:parent.width;text:row.modelData.caption;textFormat:Text.PlainText
                        font.family:"Noto Sans";font.pixelSize:14*popup.u
                        elide:Text.ElideRight;color:row.highlighted?"white":"#434340"
                    }
                }
                Text {
                    id:source
                    anchors.right:parent.right;anchors.rightMargin:10*popup.u;anchors.verticalCenter:parent.verticalCenter
                    text:row.kind==="bookmark"?"Bookmark":row.kind==="history"?"History":""
                    font.family:"Noto Sans";font.pixelSize:14*popup.u;color:row.highlighted?"white":"#434340"
                }
                Rectangle {visible:row.index>0;anchors.top:parent.top;width:parent.width;height:Math.max(1,popup.u);color:"#aaa9a5"}
                PenInput {id:tap;anchors.fill:parent;guard:popup.shell;onGesture:popup.choose(row.index)}
            }
        }
    }
}
