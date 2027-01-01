// SPDX-License-Identifier: MPL-2.0
import QtQuick

// Local about: pages. Never expose logs, even anonymous ones, to web content.
Rectangle {
    id:view
    objectName:"localLogPage"
    required property var shell
    required property var panes
    readonly property bool timing:panes.mode==="timings"
    readonly property real u:Math.min(shell.u,width/615,height/460)
    readonly property var rows:timing?panes.timingRows:shell.diagnostics.events
    readonly property int count:Math.max(1,Math.floor((footer.y-table.y-48*u)/(48*u)))
    readonly property int pages:Math.max(1,Math.ceil(rows.length/count))
    property int page:0
    property bool confirming:false
    onPagesChanged:page=Math.min(page,pages-1)
    function turn(step) {
        page=Math.min(pages-1,Math.max(0,page+step))
        confirming=false
    }
    function clearLog() {
        if (!confirming) {confirming=true;return}
        confirming=false
        if (timing) panes.load("clearTimings")
        else {
            shell.diagnostics.events=[]
            if (panes.keyboardMode) panes.firstChoice()
        }
    }
    color:"#fafaf7"
    component Label:Text {
        font.family:"Noto Sans";font.pixelSize:16*view.u;color:"#22221e"
        textFormat:Text.PlainText;elide:Text.ElideRight
        verticalAlignment:Text.AlignVCenter
    }
    component Tool:ControlKey {unit:view.u;guard:view.shell}
    Rectangle {
        width:parent.width;height:58*view.u;color:"#e5e5e1"
        readonly property bool navigationHeader:true
        Tool {title:"Back";icon:"back";anchors.verticalCenter:parent.verticalCenter;x:4*view.u;onTapped:view.panes.back()}
        Label {text:view.timing?"about:timings":"about:events";x:66*view.u;height:parent.height;font.weight:Font.Medium}
        Tool {title:"Close";icon:"close";anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter;onTapped:view.panes.close()}
    }
    Column {
        id:intro
        x:28*view.u;y:78*view.u;width:parent.width-2*x;spacing:8*view.u
        Label {text:view.timing?"Page timings":"Session log";font.pixelSize:26*view.u;font.weight:Font.DemiBold}
        Label {
            width:parent.width;wrapMode:Text.Wrap;color:"#484842"
            text:view.timing?
                "Times in ms. Load ends with the last page data. Render runs from first paint to the last frame sent to the display. Total counts overlap once. Capture measures frame preparation. Size is the render resolution. Ink refresh is excluded.":
                "Time since Pallida opened. Only the last 60 events are kept, until you quit. Private pages and addresses are excluded."
        }
        Label {
            visible:view.timing && !!text
            width:parent.width;wrapMode:Text.Wrap
            text:view.timing?[
                view.rows.some(r=>r.readyOnly)?"* Image ready only.":"",
                view.rows.some(r=>r.loadFallback)?"~ Browser load signal.":"",
                view.rows.some(r=>r.render==null)?"— First paint unavailable.":""
            ].filter(Boolean).join("  "):""
        }
        Label {
            visible:!!text;width:parent.width;wrapMode:Text.Wrap
            text:view.panes.busy?"Working…":view.panes.alert
        }
    }
    Column {
        id:table
        y:intro.y+intro.height+20*view.u
        x:intro.x;width:intro.width
        component Line:Rectangle {
            id:line
            property var row:null
            readonly property var cells: view.timing ?
                (row ? [row.version,row.renderer==="native"?"Native":row.renderer==="compare"?"Compare":row.route?"In-page":"Page",row.full?"Full":"Normal",
                       (row.loadFallback?"~":"")+row.load,
                       row.render==null?"—":row.render+(row.readyOnly?"*":""),
                       row.total+(row.readyOnly?"*":""),row.capture,row.jpegQuality?row.jpegQuality+"%":"—",
                       row.renderPercent?row.renderPercent+"%":"—",row.zoom?row.zoom+"%":"—"] :
                       ["Version","Type","View","Load","Render","Total","Capture","JPEG","Size","Zoom"]) :
                (row ? [(row.ms/1000).toFixed(2)+" s",row.label] : ["Elapsed","Event"])
            width:table.width;height:48*view.u;color:row?"transparent":"#e8e8e3"
            Row {
                anchors.fill:parent
                Repeater {
                    model:line.cells
                    Label {
                        required property var modelData
                        required property int index
                        text:String(modelData)
                        font.pixelSize:(view.timing?13:16)*view.u
                        fontSizeMode:Text.HorizontalFit
                        minimumPixelSize:Math.max(5,Math.round(10*view.u))
                        height:line.height
                        width:view.timing?line.width/line.cells.length:index===0?line.width*.24:line.width*.76
                        leftPadding:4*view.u;rightPadding:4*view.u
                        horizontalAlignment:view.timing && index>=3 ? Text.AlignRight : Text.AlignLeft
                        font.weight:line.row?Font.Normal:Font.DemiBold
                    }
                }
            }
            Rectangle {width:line.width;height:Math.max(1,view.u);color:"#bebeb7";anchors.bottom:line.bottom}
        }
        Line {}
        Repeater {
            model:view.rows.slice(view.page*view.count,(view.page+1)*view.count)
            Line {required property var modelData;row:modelData}
        }
        Label {
            visible:!view.rows.length;width:table.width;topPadding:32*view.u
            horizontalAlignment:Text.AlignHCenter;wrapMode:Text.Wrap
            text:view.timing?"No timings yet. Load a page in a regular tab.":"No events yet."
        }
    }
    Rectangle {
        id:footer
        width:parent.width;height:70*view.u;anchors.bottom:parent.bottom;color:"#efefeb"
        Row {
            x:20*view.u;anchors.verticalCenter:parent.verticalCenter;spacing:8*view.u
            Tool {icon:"back";title:"Previous page";enabled:view.page>0;onTapped:view.turn(-1)}
            Label {height:48*view.u;text:"Page "+(view.page+1)+" of "+view.pages;horizontalAlignment:Text.AlignHCenter;width:130*view.u}
            Tool {icon:"forward";title:"Next page";enabled:view.page+1<view.pages;onTapped:view.turn(1)}
        }
        Row {
            anchors.right:parent.right;anchors.rightMargin:20*view.u
            anchors.verticalCenter:parent.verticalCenter;spacing:12*view.u
            Tool {label:"Cancel";width:94*view.u;visible:view.confirming;onTapped:view.confirming=false}
            Tool {
                label:view.confirming?"Confirm clear":"Clear log";width:148*view.u
                enabled:view.rows.length>0;framed:true;selected:view.confirming
                onTapped:view.clearLog()
            }
        }
    }
}
