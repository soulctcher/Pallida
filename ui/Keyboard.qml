// SPDX-License-Identifier: MPL-2.0
import QtQuick

Rectangle {
    id: keys
    required property real unit
    required property var guard
    property bool shifted: false
    property bool symbols: false
    signal typed(string value)
    signal dismiss()
    color: "#e6e6e3"
    readonly property real gap: Math.max(3, Math.round(5 * unit))
    readonly property real step: (width - gap) / 10
    readonly property real rowHeight: Math.min(step * 1.18, 56 * unit, parent.height * .088)
    height: rowHeight * 5 + gap
    onVisibleChanged: if (!visible) { shifted = false; symbols = false }
    readonly property var letters: [
        "1234567890".split(""), "qwertyuiop".split(""), "asdfghjkl".split(""),
        ["Shift","z","x","c","v","b","n","m","Erase"]]
    readonly property var marks: [
        "!@#$%^&*()".split(""), "-_=+[]{}<>".split(""),
        ["/","?",":",";","'","\"","~","`","|"],
        ["\\",",",".","@","#","$","%","Erase"]]
    function rows() {
        return (symbols ? marks : letters).concat([[symbols ? "ABC" : "#+=", "Tab", "/", "Space", ".", "Enter", "Hide"]])
    }
    function weight(value) {
        if (value === "Space") return 2.9
        if (value === "Enter") return 1.5
        if (value === "Hide" || value === "ABC" || value === "#+=") return 1.3
        if (value === "Shift" || value === "Erase") return 1.5
        return 1
    }
    function activate(value) {
        if (value === "Shift") shifted = !shifted
        else if (value === "#+=" || value === "ABC") { symbols = !symbols; shifted = false }
        else if (value === "Hide") dismiss()
        else {
            typed(value === "Erase" ? "Backspace" : value === "Space" ? " " : value)
            shifted = false
        }
    }
    Repeater {
        model: keys.rows()
        Row {
            id: line
            required property int index
            required property var modelData
            anchors.horizontalCenter: parent.horizontalCenter
            y: keys.gap + index * keys.rowHeight
            spacing: keys.gap
            Repeater {
                model: line.modelData
                ControlKey {
                    required property string modelData
                    width: keys.step * keys.weight(modelData) - keys.gap
                    height: keys.rowHeight - keys.gap
                    label: keys.shifted && modelData.length === 1 ? modelData.toUpperCase() : modelData
                    unit: keys.unit
                    guard: keys.guard
                    framed: true
                    selected: (label === "Shift" && keys.shifted) || label === "Enter"
                    onTapped: keys.activate(label)
                }
            }
        }
    }
}
