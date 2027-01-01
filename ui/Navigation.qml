// SPDX-License-Identifier: MPL-2.0
import QtQuick

Item {
    id: nav
    required property var shell
    required property var panes
    readonly property real unit: shell.u
    readonly property real strip: shell.tabList.length>1 ? 45*unit : 0
    readonly property real favorites: shell.options.bar ? 44*unit : 0
    readonly property real barHeight: shell.bar+strip+favorites
    readonly property var controls: shell.options.layout.split(",")
    readonly property int activeIndex: shell.tabList.findIndex(t=>t.id===shell.activeTab)
    readonly property int start: Math.max(0, Math.min(activeIndex-1,shell.tabList.length-3))
    readonly property real toolWidth: Math.min(50*unit,(width-144*unit)/(controls.length+1+(shell.privateMode?1:0))-3*unit)
    readonly property real spare: width - (controls.length+1+(shell.privateMode?1:0))*toolWidth - (controls.length+3+(shell.privateMode?1:0))*3*unit
    readonly property real flexible: Math.max(0,(spare-150*unit)/(controls.filter(k=>k==="space").length+1))
    component Tool: ControlKey { unit:nav.unit; guard:nav.shell; width:nav.toolWidth }
    Row {
        visible: nav.strip>0
        enabled: nav.shell.ready && !nav.shell.fatal
        height:nav.strip
        spacing:2*nav.unit
        Repeater {
            model: nav.shell.tabList.slice(nav.start,nav.start+3)
            Rectangle {
                id:tab
                required property var modelData
                readonly property bool active:modelData.id===nav.shell.activeTab
                width:(nav.width-102*nav.unit)/Math.min(3,Math.max(1,nav.shell.tabList.length))
                height:nav.strip
                radius:4*nav.unit
                color:active?"#fafaf8":"#dededb"
                Rectangle { visible:tab.active; width:parent.width; height:3*nav.unit; color:tab.modelData.private?"#613896":"#222222" }
                Text {
                    x:10*nav.unit; width:parent.width-53*nav.unit; anchors.verticalCenter:parent.verticalCenter
                    text:(tab.modelData.private && tab.modelData.title!=="Private Browsing"?"Private · ":"")+tab.modelData.title
                    font.family:"Noto Sans"; font.pixelSize:15*nav.unit
                    font.weight:tab.active?Font.DemiBold:Font.Normal
                    elide:Text.ElideRight; textFormat:Text.PlainText
                }
                PenInput {
                    anchors.fill:parent; anchors.rightMargin:40*nav.unit; guard:nav.shell; holdMenu:true
                    onGesture: (s,e,held) => { if (held) nav.panes.tabActions(tab.modelData); else nav.shell.action("switchTab",tab.modelData.id) }
                }
                Tool {
                    icon:"close"; title:"Close tab"; width:40*nav.unit; height:parent.height
                    anchors.right:parent.right
                    onTapped:nav.shell.action("closeTab",tab.modelData.id)
                }
            }
        }
        Tool { icon:"new"; title:"New tab"; width:46*nav.unit; height:parent.height; onTapped:nav.shell.action("newTab") }
        Tool { icon:"tabs"; title:"List all tabs"; width:46*nav.unit; height:parent.height; onTapped:nav.panes.open("tabs") }
    }
    Row {
        anchors.horizontalCenter:parent.horizontalCenter
        y:nav.strip+5*nav.unit
        spacing:3*nav.unit
        visible: !nav.shell.editingAddress
        Tool {
            visible: nav.shell.privateMode
            enabled: nav.shell.ready && !nav.shell.fatal
            icon:"private"; title:"Private Browsing"; selected:true
            color:"#5b3288"
            onTapped:nav.panes.open("privateInfo")
        }
        Repeater {
            model:nav.controls
            Item {
                id:slot
                required property string modelData
                width:modelData==="address"?nav.spare-nav.flexible*nav.controls.filter(k=>k==="space").length:
                          nav.toolWidth+(modelData==="space"?nav.flexible:0)
                height:48*nav.unit
                Loader {
                    anchors.fill:parent
                    sourceComponent:slot.modelData==="address"?addressField:slot.modelData==="divider"?divider:
                                    slot.modelData==="space"?null:button
                }
                Component {
                    id:button
                    Tool {
                        readonly property bool stopping: slot.modelData==="reload" && nav.shell.loading
                        title:stopping ? "Stop" : nav.shell.labels[slot.modelData] || ""
                        icon:stopping ? "stop" : slot.modelData
                        enabled:(stopping || nav.shell.ready) && !nav.shell.fatal
                        selected:slot.modelData==="keyboard"&&nav.shell.keyboardOpen
                        onTapped:if(stopping)nav.shell.stopLoading();else nav.shell.tool(slot.modelData)
                    }
                }
                Component {
                    id:divider
                    Item { Rectangle { anchors.centerIn:parent; width:Math.max(1,nav.unit); height:32*nav.unit; color:"#787874" } }
                }
            }
        }
        Tool { title:"Application menu"; icon:"menu"; selected:nav.shell.menu; enabled:nav.shell.ready&&!nav.shell.fatal; onTapped:nav.shell.showMenu() }
        Tool { title:"Close Pallida"; icon:"close"; onTapped:nav.shell.close() }
    }
    Component {
        id:addressField
        Rectangle {
            radius:6*nav.unit
            color:nav.shell.pageBusy ? "#202020" : siteHit.pressed?"#ccccca":"#e7e7e3"
            Tool {
                id:lock
                readonly property bool inlineStop: nav.shell.loading && !nav.controls.includes("reload")
                visible:nav.shell.pageBusy || (!!nav.shell.security && !nav.shell.status && nav.shell.ready)
                enabled:!nav.shell.fatal && (!nav.shell.pageBusy || inlineStop)
                selected:nav.shell.pageBusy
                opacity:1
                width:visible ? 44*nav.unit : 0; height:parent.height
                title:nav.shell.pageBusy ? (inlineStop?"Stop":"Loading") : nav.shell.security==="secure"?"Connection secure":"Connection not secure"
                icon:nav.shell.pageBusy ? (inlineStop?"stop":"loading") : nav.shell.security
                onTapped:if(inlineStop)nav.shell.stopLoading();else nav.panes.load("identity",nav.shell.documentKey)
            }
            Text {
                anchors.fill:parent; anchors.leftMargin:lock.width+(lock.visible?0:10*nav.unit); anchors.rightMargin:starButton.width+6*nav.unit
                font.family:"Noto Sans"; font.pixelSize:17*nav.unit; font.weight:nav.shell.pageBusy?Font.DemiBold:Font.Medium
                color:nav.shell.pageBusy?"white":"#171717"
                textFormat:Text.PlainText
                text:nav.shell.navigationText
                elide:Text.ElideMiddle; verticalAlignment:Text.AlignVCenter
            }
            PenInput {
                id:siteHit; holdMenu:!!nav.shell.address
                guard:nav.shell; anchors.fill:parent; anchors.leftMargin:lock.width; anchors.rightMargin:starButton.width
                enabled:nav.shell.ready&&!nav.shell.fatal
                onGesture:(s,e,held)=>{if(held && nav.shell.address)nav.panes.pageActions();else nav.shell.edit()}
            }
            Tool {
                id:starButton
                title:nav.shell.star?"Edit bookmark":"Bookmark this page"
                icon:nav.shell.star?"starred":"star"; anchors.right:parent.right
                visible:!nav.shell.pageBusy
                width:visible?44*nav.unit:0; height:parent.height
                enabled:nav.shell.ready&&!nav.shell.fatal&&nav.shell.address.startsWith("https://")
                onTapped:nav.panes.bookmark()
            }
        }
    }
    Row {
        y:nav.strip+nav.shell.bar
        height:nav.favorites
        visible:nav.favorites>0 && !nav.shell.editingAddress
        enabled: nav.shell.ready && !nav.shell.fatal
        Repeater {
            model:nav.shell.favorites.slice(0,4)
            Rectangle {
                id:link
                required property var modelData
                width:(nav.width-52*nav.unit)/Math.min(4,Math.max(1,nav.shell.favorites.length))
                height:parent.height
                color:hit.pressed?"#d6d6d2":"transparent"
                BookmarkIcon {
                    dataItem:link.modelData; unit:nav.unit; shell:nav.shell
                    x:8*nav.unit; anchors.verticalCenter:parent.verticalCenter
                }
                Text {
                    anchors.fill:parent; anchors.leftMargin:40*nav.unit; anchors.rightMargin:10*nav.unit
                    text:link.modelData.title
                    font.family:"Noto Sans"; font.pixelSize:15*nav.unit
                    verticalAlignment:Text.AlignVCenter; elide:Text.ElideRight; textFormat:Text.PlainText
                }
                PenInput {
                    id:hit; guard:nav.shell; anchors.fill:parent; holdMenu:true
                    onGesture:(s,e,held)=>{if(held)nav.panes.bookmarkActions(link.modelData);else nav.panes.openSaved(link.modelData)}
                }
            }
        }
        Text {
            visible:nav.shell.favorites.length===0
            width:nav.width-52*nav.unit; height:parent.height
            leftPadding:12*nav.unit; text:"Tap the star to add a bookmark."
            verticalAlignment:Text.AlignVCenter; font.family:"Noto Sans"; font.pixelSize:15*nav.unit
        }
        Tool { title:"All bookmarks"; icon:"bookmarks"; width:50*nav.unit; height:parent.height; onTapped:nav.panes.load("bookmarks") }
    }
}
