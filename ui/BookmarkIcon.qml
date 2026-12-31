// SPDX-License-Identifier: MPL-2.0
import QtQuick

Item {
    id: mark
    required property var shell
    required property var dataItem
    required property real unit
    width: 25*unit; height:width
    Image {
        id: icon
        objectName:"bookmarkFavicon"
        anchors.fill:parent; fillMode:Image.PreserveAspectFit
        source:mark.dataItem.icon?.startsWith("data:image/png;base64,") ? mark.dataItem.icon : ""
    }
    ControlKey {
        anchors.centerIn:parent
        visible:!!mark.dataItem.folder
        unit:mark.unit;guard:mark.shell; enabled:false;opacity:1
        icon:"folder"; width:parent.width;height:parent.height
    }
    Rectangle {
        anchors.fill:parent; radius:4*mark.unit
        visible:!mark.dataItem.folder && icon.status!==Image.Ready
        border.width:Math.max(1,mark.unit);border.color:"#454542";color:"#eeeee9"
        Text {
            anchors.centerIn:parent; textFormat:Text.PlainText
            text:(mark.dataItem.host||mark.dataItem.title||"?").replace(/^www\./,"").slice(0,1).toUpperCase()
            font.family:"Noto Sans"; font.pixelSize:15*mark.unit; font.weight:Font.DemiBold
        }
    }
}
