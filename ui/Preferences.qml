// SPDX-License-Identifier: MPL-2.0
import QtQuick

// Local about:preferences route. Desktop-only switches never cross into the
// web page and the normal AppLoad keyboard and pen handling remain available.
Rectangle {
    id: prefs
    required property var shell
    required property var panes
    readonly property real u:Math.max(.36,Math.min(shell.u,width/668,height/626))
    readonly property real rail:220*u
    readonly property real inner:width-rail-48*u
    readonly property string section:panes.section
    readonly property string query:search.text.trim().toLowerCase()
    readonly property var groups:[
        ["general","General","settings"],["search","Search","find"],["privacy","Privacy & Security","secure"],
        ["passwords","Passwords","key"],["downloads","Downloads","downloads"],["appearance","Appearance","options"]
    ]
    readonly property var providers:["Google","Bing","DuckDuckGo","Brave","Startpage","Wikipedia"]
    readonly property var general:[
        ["Home","home",shell.options.home==="about:blank"?"New Tab":shell.options.home||"New Tab","home"],
        ["Customize Toolbar","settings","Choose controls and change their order","customize"],
        ["Bookmarks Toolbar","bookmarks",shell.options.bar?"On":"Off","bar"],
        ["Save as PDF","print",panes.folderLabel,"folders"]
    ]
    readonly property var actions:general.concat([
        ["Default search engine","find",shell.provider,"search"],
        ["Cookies and site data","options","Site storage and cookie protection","cookies"],
        ["Clear browsing data","history","Cache, cookies and history","clear"],
        ["Saved passwords","key","View and edit logins","passwords"],
        ["Save files to","folder",panes.settings.download||"Downloads","downloads"],
        ["Always ask where to save files","downloads",panes.settings.askWhere?"On":"Off","downloads"]
    ])
    readonly property var results:query?actions.filter(row=>row.join(" ").toLowerCase().includes(query)):general
    property int page:0
    color:"#fafaf7"
    function select(name) {
        search.clear()
        page=0
        shell.keyboardOpen=false
        panes.focusField=null
        shell.forceActiveFocus()
        if(name==="privacy") {panes.open("privacy");return}
        if(name==="passwords"){panes.open("privacy");panes.load("passwords");return}
        if(name==="home"){panes.open("home");return}
        panes.section=name
    }
    function invoke(action) {
        if(action==="customize")panes.customize("settings")
        else if(action==="bar")panes.load("setBar",shell.options.bar?"off":"on")
        else if(action==="folders")panes.load("folders")
        else if(action==="cookies"||action==="clear"){panes.clearParent="privacy";panes.open(action)}
        else select(action)
    }
    function advance() {
        if(query && results.length===1)invoke(results[0][3])
        else {shell.keyboardOpen=false;shell.forceActiveFocus()}
    }
    component Label: Text {
        font.family:"Noto Sans";font.pixelSize:16*prefs.u;color:"#21211e"
        elide:Text.ElideRight;textFormat:Text.PlainText
    }
    component Tool:ControlKey {unit:prefs.u;guard:prefs.shell}
    component Line:Rectangle {height:Math.max(1,prefs.u);width:parent.width;color:"#c1c1bb"}
    component Option: Rectangle {
        id:option
        property string label
        property string caption
        property string symbol
        property string value:"›"
        property bool checked:false
        signal clicked()
        width:prefs.inner; height:(caption?72:56)*prefs.u
        color:hit.pressed?"#d8d8d4":"transparent"
        Tool {enabled:false;opacity:1;icon:option.symbol;width:38*prefs.u;anchors.verticalCenter:parent.verticalCenter;visible:!!option.symbol}
        Column {
            anchors.verticalCenter:parent.verticalCenter
            x:(option.symbol?45:8)*prefs.u; width:parent.width-x-right.width-18*prefs.u
            Label {text:option.label;width:parent.width;font.weight:option.checked?Font.DemiBold:Font.Medium}
            Label {text:option.caption;width:parent.width;visible:!!text;color:"#494944";font.pixelSize:14*prefs.u}
        }
        Label {id:right;text:option.checked?"✓":option.value;anchors.right:parent.right;anchors.rightMargin:6*prefs.u;anchors.verticalCenter:parent.verticalCenter;font.weight:Font.DemiBold;font.pixelSize:19*prefs.u}
        Line {anchors.bottom:parent.bottom}
        PenInput {id:hit;guard:prefs.shell;anchors.fill:parent;onGesture:option.clicked()}
    }
    Rectangle {width:prefs.rail;height:parent.height;color:"#efefeb"}
    Rectangle {width:parent.width;height:58*prefs.u;color:"#e5e5e1"
        Tool {icon:"back";title:"Back";x:4*prefs.u;y:5*prefs.u;onTapped:{if(prefs.query)search.clear();else if(prefs.section!=="general")prefs.select("general");else prefs.panes.close()}}
        Label {anchors.verticalCenter:parent.verticalCenter;x:68*prefs.u;text:"about:preferences"+(prefs.section==="general"?"":"#"+prefs.section);font.weight:Font.Medium}
        Tool {title:"Close";icon:"close";anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter;onTapped:prefs.panes.close()}
        Line {anchors.bottom:parent.bottom}
    }
    Column {
        x:10*prefs.u; y:88*prefs.u; width:prefs.rail-20*prefs.u;spacing:6*prefs.u
        Row {
            height:65*prefs.u;spacing:9*prefs.u
            Image {width:43*prefs.u;height:width;source:"fox.svg";sourceSize.width:width;sourceSize.height:height}
            Label {text:"Settings";font.pixelSize:24*prefs.u;font.weight:Font.DemiBold;height:43*prefs.u;verticalAlignment:Text.AlignVCenter}
        }
        Repeater {
            model:prefs.groups
            Rectangle {
                id:category
                required property var modelData
                property string label:modelData[1]
                readonly property bool selected:!prefs.query && prefs.section===modelData[0]
                height:53*prefs.u;width:prefs.rail-20*prefs.u;radius:6*prefs.u
                color:selected?"#242420":selection.pressed?"#d2d2cf":"transparent"
                Tool {icon:category.modelData[2];selected:category.selected;width:40*prefs.u;anchors.verticalCenter:parent.verticalCenter;enabled:false;opacity:1}
                Label {text:category.label;x:43*prefs.u;anchors.verticalCenter:parent.verticalCenter;width:parent.width-x-3*prefs.u;
                    color:category.selected?"white":"#151514";font.pixelSize:15*prefs.u;font.weight:category.selected?Font.DemiBold:Font.Medium}
                PenInput {id:selection;guard:prefs.shell;anchors.fill:parent;onGesture:prefs.select(category.modelData[0])}
            }
        }
    }
    Column {
        x:prefs.rail+24*prefs.u;y:86*prefs.u;width:prefs.inner;spacing:10*prefs.u
        Rectangle {
            width:parent.width;height:48*prefs.u;radius:8*prefs.u
            border.width:(search.activeFocus?2:1)*prefs.u;border.color:"#33332e"
            Tool {icon:"find";width:42*prefs.u;enabled:false;opacity:1}
            Label {x:44*prefs.u;text:"Find in Settings";visible:!search.text;color:"#555550";anchors.verticalCenter:parent.verticalCenter}
            TextInput {
                id:search;objectName:"settingsFilter"
                x:44*prefs.u;anchors.verticalCenter:parent.verticalCenter;width:parent.width-88*prefs.u
                clip:true;font.family:"Noto Sans";font.pixelSize:17*prefs.u;maximumLength:80
                Keys.onReturnPressed:prefs.advance()
                Keys.onEnterPressed:prefs.advance()
                onAccepted:prefs.advance()
                onTextChanged:prefs.page=0
                Keys.onEscapePressed:{if(text)clear();else prefs.panes.back()}
            }
            PenInput {guard:prefs.shell;anchors.fill:parent;anchors.rightMargin:42*prefs.u
                onGesture:{prefs.panes.focusField=search;search.forceActiveFocus();prefs.shell.keyboardOpen=true}}
            Tool {title:"Clear search";icon:"close";visible:!!prefs.query;anchors.right:parent.right;width:42*prefs.u;onTapped:search.clear()}
        }
        Label {
            width:parent.width;height:46*prefs.u;verticalAlignment:Text.AlignVCenter
            text:prefs.query?"Search results":prefs.groups.find(item=>item[0]===prefs.section)?.[1]||"General"
            font.pixelSize:24*prefs.u;font.weight:Font.DemiBold
        }
        Column {
            visible:!!prefs.query || prefs.section==="general" || prefs.section==="appearance"
            width:parent.width
            Repeater {
                model:prefs.query?prefs.results.slice(prefs.page*4,prefs.page*4+4):prefs.section==="appearance"?prefs.general.slice(1,3):prefs.general
                Option {
                    required property var modelData
                    label:modelData[0];symbol:modelData[1];caption:modelData[2];value:modelData[3]==="bar"?"":"›"
                    onClicked:prefs.invoke(modelData[3])
                }
            }
            Label {visible:prefs.results.length===0;text:"No settings found. Try a different word.";width:prefs.inner;wrapMode:Text.Wrap}
            Row {
                visible:!!prefs.query && prefs.results.length>4
                Tool {title:"Previous settings";icon:"back";enabled:prefs.page>0;onTapped:prefs.page--}
                Label {width:prefs.inner-100*prefs.u;horizontalAlignment:Text.AlignHCenter;anchors.verticalCenter:parent.verticalCenter;text:"Page "+(prefs.page+1)}
                Tool {title:"Next settings";icon:"forward";enabled:(prefs.page+1)*4<prefs.results.length;onTapped:prefs.page++}
            }
        }
        Column {
            visible:!prefs.query && prefs.section==="search"; width:parent.width
            Label {text:"Default search engine";font.weight:Font.DemiBold;font.pixelSize:18*prefs.u}
            Label {text:"Used when you search from the address bar.";topPadding:6*prefs.u;bottomPadding:10*prefs.u;font.pixelSize:14*prefs.u;color:"#474744"}
            Repeater {
                model:prefs.providers
                Option {
                    required property string modelData
                    label:modelData;value:"";checked:prefs.shell.provider===modelData
                    onClicked:prefs.panes.load("saveSearch",modelData)
                }
            }
        }
        Column {
            visible:!prefs.query && prefs.section==="downloads";width:parent.width;spacing:9*prefs.u
            Label {text:"Files and applications";font.weight:Font.DemiBold;font.pixelSize:18*prefs.u}
            Option {label:"Save files to";symbol:"folder";caption:prefs.panes.settings.download||"Downloads";value:"Browse…";onClicked:prefs.panes.open("destination")}
            Option {label:"Always ask where to save files";value:prefs.panes.settings.askWhere?"On":"Off";onClicked:prefs.panes.destination(prefs.panes.settings.download||"Downloads",!prefs.panes.settings.askWhere)}
            Label {text:"Downloads stay in Pallida’s private folder. When asking is on, choose a final folder as each download finishes.";width:prefs.inner;wrapMode:Text.Wrap;font.pixelSize:15*prefs.u;color:"#494944"}
            Option {label:"Open Downloads";symbol:"downloads";onClicked:prefs.panes.load("downloads")}
            Option {label:"Save as PDF";symbol:"print";caption:"My files · "+prefs.panes.folderLabel;onClicked:prefs.panes.load("folders")}
        }
        Label {text:prefs.panes.busy?"Working…":prefs.panes.alert;width:prefs.inner;visible:!!text;wrapMode:Text.Wrap;font.weight:Font.Medium}
    }
}
