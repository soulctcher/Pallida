// SPDX-License-Identifier: MPL-2.0
import QtQuick

// Text remains a Qt glyph run all the way to display resolution. Gecko
// has already decided the line breaks and the geometry of each fragment.
Rectangle {
    id: sheet
    objectName: "nativeSheet"
    required property var scene
    required property bool outlines
    readonly property real sx: scene ? width / scene.w : 1
    readonly property real sy: scene ? height / scene.h : 1
    readonly property var families: {
        const known=Object.create(null)
        for (const family of Qt.fontFamilies()) known[family]=true
        return known
    }
    function fontFor(part) {
        if (part.family && families[part.family]) return part.family
        if (part.generic==="mono") return "Noto Sans Mono"
        if (part.generic==="serif") return families["EB Garamond"] ? "EB Garamond" : "Noto Serif"
        return "Noto Sans"
    }
    color: scene ? scene.paper : "white"
    clip: true

    // Keep the existing Qt items for the next frame. Most text pages
    // need only a few different lines, even after a change in layout.
    property var runs:({text:[],rect:[],image:[],missing:[]})
    signal decodeFailed(var failed)
    function checkImages() {
        // Let redraw finish before replacing failed delegates.
        const failed=runs.image.filter(item=>item.status===Image.Error).map(item=>item.part.source)
        if (failed.length) decodeFailed(failed)
    }
    property bool initialized:false
    onSceneChanged:if (initialized) redraw()
    Component.onCompleted:{initialized=true;redraw()}
    function redraw() {
        const used={text:0,image:0,rect:0,missing:0}
        const source={text:words,image:picture,rect:background,missing:omission}
        if (scene) {
            for (let i=0;i<scene.parts.length;i++) {
                const p=scene.parts[i]
                const list=runs[p.kind]
                const index=used[p.kind]++
                if (index===list.length) {
                    list.push(source[p.kind].createObject(sheet,{part:p,z:i}))
                } else {
                    list[index].part=p
                    list[index].z=i
                    list[index].visible=true
                }
            }
        }
        for (const kind of ["text","image","rect","missing"]) {
            const list=runs[kind]
            if (kind==="text") {
                // Reuse glyph items after moving between a short article
                // and a denser list. Release the prior page's strings.
                for (let j=used[kind];j<list.length;j++) {
                    if (list[j].part!==emptyRun) {
                        list[j].visible=false
                        list[j].part=emptyRun
                    }
                }
            } else while (list.length>used[kind]) {
                const old=list.pop()
                old.visible=false
                old.destroy()
            }
        }
    }
    readonly property var emptyRun: ({x:0,y:0,w:1,h:1,c:"#000000",text:"",size:1,weight:400,generic:"sans"})

    Component {
        id:words
        Text {
            id:line
            objectName:"nativeLine"
            required property var part
            x:part.x*sheet.sx
            y:(part.y+part.h/2)*sheet.sy-height/2
            textFormat:Text.PlainText
            wrapMode:Text.NoWrap
            text:part.text
            color:part.c
            font.family:sheet.fontFor(part)
            font.pixelSize:Math.max(1,Math.round(part.size*sheet.sy))
            font.weight:part.weight
            font.italic:!!part.italic
            font.underline:!!part.underline
            // Font fallback and hinting vary. Keep the start and end of
            // the line anchored to Gecko's measured text rectangle.
            transform:Scale {xScale:line.part.w*sheet.sx/Math.max(1,line.implicitWidth)}
        }
    }
    Component {
        id:picture
        Image {
            objectName:"nativeImage"
            required property var part
            x:part.x*sheet.sx
            y:part.y*sheet.sy
            width:part.w*sheet.sx
            height:part.h*sheet.sy
            source:part.source
            cache:false
            smooth:true
            onStatusChanged:if (status===Image.Error) Qt.callLater(sheet.checkImages)
        }
    }
    Component {
        id:omission
        Rectangle {
            objectName:"missingRegion"
            required property var part
            x:part.x*sheet.sx
            y:part.y*sheet.sy
            width:part.w*sheet.sx
            height:part.h*sheet.sy
            color:"#f2f2ef"
            clip:true
            border.color:"#696964"
            border.width:Math.max(1,Math.round(sheet.sx))
            readonly property string reason:part.reason
            Text {
                anchors.centerIn:parent
                width:Math.max(0,parent.width-6*sheet.sx)
                horizontalAlignment:Text.AlignHCenter
                font.family:"Noto Sans"
                font.pixelSize:Math.max(1,Math.min(15*sheet.sy,parent.height*.65))
                visible:width>=10*sheet.sx && parent.height>=10*sheet.sy
                color:"#393936"
                text:width<150*sheet.sx?"×":parent.reason==="memory"?"Low memory · Retry":
                     parent.reason==="load"?"Image failed to load":parent.reason==="layout"?"Layout unavailable":"Image missing · Retry"
                elide:Text.ElideRight
            }
        }
    }
    Component {
        id:background
        Rectangle {
            required property var part
            x:part.x*sheet.sx
            y:part.y*sheet.sy
            width:part.w*sheet.sx
            height:part.h*sheet.sy
            color:part.c||"transparent"
            border.width:part.thickness ? Math.max(1,Math.round(part.thickness*sheet.sx)) : 0
            border.color:part.stroke||"transparent"
            radius:(part.radius||0)*sheet.sx
        }
    }
    Repeater {
        model: sheet.outlines && sheet.scene ? sheet.scene.parts : []
        delegate: Rectangle {
            required property var modelData
            z: 300
            x:modelData.x*sheet.sx
            y:modelData.y*sheet.sy
            width:modelData.w*sheet.sx
            height:modelData.h*sheet.sy
            border.width:Math.max(1,sheet.sx)
            border.color:"#a54024"
            color:"transparent"
        }
    }
}
