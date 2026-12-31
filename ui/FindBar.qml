// SPDX-License-Identifier: MPL-2.0
import QtQuick

Rectangle {
    id:bar
    required property var shell
    readonly property real u:Math.min(shell.u,width/620)
    height:visible?108*u:0
    color:"#f5f5ef"
    property bool match:false
    property bool words:false
    property bool accents:false
    property bool highlight:true
    property string message:""
    property bool pending:false
    property int queued:0
    property bool rerun:false
    function begin() {
        input.forceActiveFocus()
        input.selectAll()
        shell.keyboardOpen=true
        if(input.text)run(0)
    }
    function stop() {
        debounce.stop()
        message=""; rerun=false; pending=false
        input.clear()
        shell.request({op:"endFind"})
    }
    function key(value) {
        if(value==="Esc"){shell.hideFind();return}
        if(value==="Enter"){shell.keyboardOpen=false;run(1);return}
        if(value==="Tab"){moveFocus(1);return}
        if(input.selectionStart!==input.selectionEnd) input.remove(input.selectionStart,input.selectionEnd)
        else if(value==="Backspace"&&input.cursorPosition>0)input.remove(input.cursorPosition-1,input.cursorPosition)
        if(value!=="Backspace")input.insert(input.cursorPosition,value)
    }
    function run(direction) {
        debounce.stop()
        if(!visible)return
        if(pending){queued=direction;rerun=true;return}
        pending=true
        message=input.text?"Finding…":""
        shell.request({op:"find",value:input.text,delta:direction,fields:{match:match,words:words,accents:accents,highlight:highlight}})
    }
    function results(result) {
        pending=false
        if(rerun){rerun=false;run(queued);return}
        message=!input.text?"":!result?"Try again":result.total===0?"Not found":
            result.total<0?"Over "+result.limit:((result.wrapped?"Wrapped · ":"")+result.current+" of "+result.total)
    }
    Timer {id:debounce;interval:360;onTriggered:bar.run(0)}
    function controls() {
        return [input].concat(Array.from(buttons.children),Array.from(options.children))
            .filter(item=>item.visible && item.enabled && (item===input || item instanceof ControlKey))
    }
    function moveFocus(step) {
        const order=controls()
        const i=order.findIndex(item=>item.activeFocus)
        shell.keyboardOpen=false
        order[(i+step+order.length)%order.length].forceActiveFocus()
    }
    function handles(event) {
        const mods=event.modifiers & ~Qt.KeypadModifier
        if (mods===Qt.ShiftModifier) return event.key===Qt.Key_Tab || event.key===Qt.Key_Backtab
        if (mods) return false
        return [Qt.Key_Tab,Qt.Key_Backtab,Qt.Key_Up,Qt.Key_Down,Qt.Key_Return,Qt.Key_Enter].includes(event.key) ||
            (!input.activeFocus && [Qt.Key_Left,Qt.Key_Right,Qt.Key_Space].includes(event.key))
    }
    Keys.onShortcutOverride:event=>{if (handles(event)) event.accepted=true}
    Keys.onPressed:event=>{
        if (!handles(event)) return
        event.accepted=true
        if ([Qt.Key_Return,Qt.Key_Enter,Qt.Key_Space].includes(event.key)) {
            const current=controls().find(item=>item.activeFocus)
            if (!event.isAutoRepeat && current && current!==input) current.tapped()
        } else {
            const reverse=event.key===Qt.Key_Backtab || event.key===Qt.Key_Up ||
                event.key===Qt.Key_Left || (event.modifiers & Qt.ShiftModifier)
            moveFocus(reverse?-1:1)
        }
    }
    component Tool: ControlKey {
        unit:bar.u;guard:bar.shell
        Rectangle {
            anchors.fill:parent;anchors.margins:2*bar.u;radius:4*bar.u;color:"transparent"
            visible:parent.activeFocus;border.width:2*bar.u;border.color:parent.inverted?"white":"#151515"
        }
    }
    Rectangle {width:parent.width;height:Math.max(1,bar.u);color:"#686863"}
    Row {
        id:buttons
        y:6*bar.u;x:8*bar.u;spacing:4*bar.u
        Rectangle {
            width:bar.width-337*bar.u; height:46*bar.u;radius:5*bar.u
            border.width:(input.activeFocus?2:1)*bar.u
            Text {
                visible:!input.text; x:10*bar.u;anchors.verticalCenter:parent.verticalCenter
                text:"Find in page";color:"#585854";font.family:"Noto Sans";font.pixelSize:17*bar.u
            }
            TextInput {
                id:input;objectName:"findInput";anchors.fill:parent;anchors.margins:7*bar.u
                verticalAlignment:TextInput.AlignVCenter;clip:true
                maximumLength:120; font.family:"Noto Sans";font.pixelSize:18*bar.u
                onTextChanged:if(bar.visible)debounce.restart()
                Keys.onReturnPressed:{bar.shell.keyboardOpen=false;bar.run(1)}
                Keys.onEnterPressed:{bar.shell.keyboardOpen=false;bar.run(1)}
                onAccepted:{bar.shell.keyboardOpen=false;bar.run(1)}
                Keys.onEscapePressed:bar.shell.hideFind()
                PenInput {anchors.fill:parent;guard:bar.shell;onGesture:p=>{input.forceActiveFocus();input.cursorPosition=input.positionAt(p.x,p.y);bar.shell.keyboardOpen=true}}
            }
        }
        Tool {title:"Previous match";icon:"back";enabled:!!input.text;onTapped:bar.run(-1)}
        Tool {title:"Next match";icon:"forward";enabled:!!input.text;onTapped:bar.run(1)}
        Text {
            width:153*bar.u; height:48*bar.u;verticalAlignment:Text.AlignVCenter
            horizontalAlignment:Text.AlignHCenter;elide:Text.ElideRight
            text:bar.message;font.family:"Noto Sans";font.pixelSize:15*bar.u
        }
        Tool {title:"Close find";icon:"close";onTapped:bar.shell.hideFind()}
    }
    Row {
        id:options
        y:55*bar.u; x:8*bar.u;spacing:5*bar.u
        Repeater {
            model:[["Highlight All","highlight"],["Match Case","match"],["Whole Words","words"],["Match Accents","accents"]]
            Tool {
                required property var modelData
                selected:bar[modelData[1]];label:modelData[0]
                height:45*bar.u; width:(bar.width-31*bar.u)/4; framed:true
                onTapped:{bar[modelData[1]]=!bar[modelData[1]];bar.run(0)}
            }
        }
    }
}
