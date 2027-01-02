// SPDX-License-Identifier: MPL-2.0
import QtQuick

// Local about:preferences route. Desktop-only switches never cross into the
// web page and the normal AppLoad keyboard and pen handling remain available.
Rectangle {
    id: prefs
    required property var shell
    required property var panes
    readonly property real u:Math.max(.36,Math.min(shell.u,width/668,height/626))
    readonly property real rail:251*u
    readonly property real inner:width-rail-48*u
    readonly property string section:panes.section
    readonly property string query:search.text.trim().toLowerCase()
    readonly property var groups:[
        ["general","Home and startup","home"],["search","Search","find"],
        ["privacy","Privacy and security","secure"],["passwords","Passwords and autofill","key"],
        ["appearance","Appearance","options"],["downloads","Downloads","downloads"],
        ["about","About Pallida","info"],["guide","Help","book"]
    ].concat(shell.options.developer?[["developer","Developer Options","developer"]]:[])
    readonly property var addressOptions:[
        ["Browsing history","Suggest visits outside private tabs.","suggestHistory","history"],
        ["Bookmarks","Include pages saved in folders.","suggestBookmarks","star"],
        ["Complete addresses","Select the suggested ending as you type.","autofillAddress","address"],
        ["Search the web","Search only when you submit.","addressSearch","find"]
    ]
    readonly property var homeOptions:[
        ["Home","home",shell.options.home==="about:blank"?"Blank tab":shell.options.home||"Blank tab","home"]
    ]
    readonly property var appearance:[
        ["Page rendering","layers",panes.rendererName,"renderer"],
        ["Customize Toolbar","settings","Choose controls and change their order","customize"],
        ["Bookmarks Toolbar","bookmarks",shell.options.bar?"On":"Off","bar"],
        ["Status Bar","statusBar",shell.options.statusBar?"On":"Off","statusBar"],
        ["Clock","clock",panes.clockName,"clock"]
    ]
    readonly property var general:homeOptions.concat([
        ["Startup","history","Home page, most recent page or blank tab","general"]
    ],appearance,panes.importUnavailable ? [] : [["Save as PDF","print",panes.folderLabel,"folders"]])
    readonly property var diagnostics: shell.options.developer ? [
        ["Page load time","history","First request to last page data","showLoad"],
        ["Render time","full","First paint to final frame submission","showRender"],
        ["Total time","history","Load and render, counting overlap once","showTotal"],
        ["Image quality","imageQuality","Show JPG quality in the status bar","showQuality"],
        ["Render resolution","resolution","Show percentage and pixel dimensions","showResolution"],
        ["Page zoom","find","Show zoom in the status bar","showZoom"],
        ["Page timings","statusBar","Last 40 regular loads on this device","timings"],
        ["Session log","book","Browser events since launch","events"]
    ] : []
    readonly property var actions:general.concat([
        ["Default search engine","find",shell.provider,"engines"],
        ["Cookies and site data","options","Site storage and cookie protection","cookies"],
        ["Clear browsing data","history","Cache, cookies and history","clear"],
        ["Saved passwords","key","View and edit logins","logins"],
        ["Ask to save passwords","key","Passwords and autofill","passwords"],
        ["Autofill logins","key","Passwords and autofill","passwords"],
        ["Save files to","folder",panes.settings.download||"Downloads","downloads"],
        ["Always ask where to save files","downloads",panes.settings.askWhere?"On":"Off","downloads"]
    ]).concat(diagnostics,addressOptions.map(row=>[row[0],row[3],"Address bar · "+row[1],"search"]))
    readonly property var results:query?actions.filter(row=>row.join(" ").toLowerCase().includes(query)):general
    property int page:0
    color:"#fafaf7"
    function select(name) {
        search.clear()
        page=0
        shell.keyboardOpen=false
        panes.focusField=null
        shell.forceActiveFocus()
        if(name==="about"){panes.load("info");return}
        if(name==="guide"){shell.action("go",panes.project+"/blob/main/docs/using-pallida.md");return}
        if(name==="home"){panes.open("home");return}
        panes.section=name
        if (panes.keyboardMode) focusOption()
    }
    function invoke(action) {
        if(action==="customize")panes.customize("settings")
        else if(action==="bar")panes.load("setBar",shell.options.bar?"off":"on")
        else if(action==="statusBar")panes.toggleDisplay(action)
        else if(action.startsWith("show"))select("developer")
        else if(action==="renderer" || action==="clock"){panes.section="appearance";panes.open(action)}
        else if(action==="timings"||action==="events")panes.openLog(action)
        else if(action==="folders")panes.load("folders")
        else if(action==="cookies"||action==="clear"){panes.section="privacy";panes.clearParent="settings";panes.open(action)}
        else if(action==="engines"){panes.section="search";panes.open("engines")}
        else if(action==="logins"){panes.section="passwords";panes.load("passwords")}
        else select(action)
    }
    function advance() {
        if(query && results.length===1)invoke(results[0][3])
        else if (panes.keyboardMode) focusOption()
        else {shell.keyboardOpen=false;shell.forceActiveFocus()}
    }
    function focusOption() {
        const option = panes.menuRows().find(row => row[0] instanceof Option)
        if (option) panes.highlight(option[0])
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
        function activateMenuItem() { clicked() }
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
        readonly property bool navigationHeader:true
        Tool {icon:"back";title:"Back";x:4*prefs.u;y:5*prefs.u;onTapped:{if(prefs.query)search.clear();else if(prefs.section!=="general")prefs.select("general");else prefs.panes.close()}}
        Label {anchors.verticalCenter:parent.verticalCenter;x:68*prefs.u;text:"about:preferences"+(prefs.section==="general"?"":"#"+prefs.section);font.weight:Font.Medium}
        Tool {title:"Close";icon:"close";anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter;onTapped:prefs.panes.close()}
        Line {anchors.bottom:parent.bottom}
    }
    Column {
        x:10*prefs.u; y:80*prefs.u; width:prefs.rail-20*prefs.u;spacing:6*prefs.u
        Row {
            height:55*prefs.u;spacing:9*prefs.u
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
                readonly property bool navCategory:true
                function activateMenuItem() { prefs.select(modelData[0]) }
                height:(prefs.groups.length>8?46:50)*prefs.u;width:prefs.rail-20*prefs.u;radius:6*prefs.u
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
            readonly property bool navigationRow:true
            border.width:(search.activeFocus?2:1)*prefs.u;border.color:"#33332e"
            Tool {icon:"find";width:42*prefs.u;enabled:false;opacity:1}
            Label {x:44*prefs.u;text:"Find in Settings";visible:!search.text;color:"#555550";anchors.verticalCenter:parent.verticalCenter}
            TextInput {
                id:search;objectName:"settingsFilter"
                x:44*prefs.u;anchors.verticalCenter:parent.verticalCenter;width:parent.width-88*prefs.u
                clip:true;font.family:"Noto Sans";font.pixelSize:17*prefs.u;maximumLength:80
                Keys.onPressed: event => prefs.panes.fieldKey(event)
                onAccepted:prefs.advance()
                onTextChanged:prefs.page=0
                Keys.onEscapePressed:prefs.panes.dismissPanel()
            }
            PenInput {guard:prefs.shell;anchors.fill:parent;anchors.rightMargin:42*prefs.u
                onGesture:{prefs.panes.focusField=search;search.forceActiveFocus();prefs.shell.keyboardOpen=true}}
            Tool {
                title:"Clear search";icon:"close";visible:!!prefs.query;anchors.right:parent.right;width:42*prefs.u
                onTapped:{search.clear();if(prefs.panes.keyboardMode)prefs.panes.highlight(search)}
            }
        }
        Label {
            width:parent.width;height:46*prefs.u;verticalAlignment:Text.AlignVCenter
            text:prefs.query?"Search results":prefs.groups.find(item=>item[0]===prefs.section)?.[1]||"Home and startup"
            font.pixelSize:24*prefs.u;font.weight:Font.DemiBold
        }
        Column {
            visible:!!prefs.query || prefs.section==="general" || prefs.section==="appearance"
            width:parent.width
            Repeater {
                model:prefs.query?prefs.results.slice(prefs.page*4,prefs.page*4+4):prefs.section==="appearance"?prefs.appearance:prefs.homeOptions
                Option {
                    required property var modelData
                    label:modelData[0];symbol:modelData[1];caption:modelData[2];value:["bar","statusBar"].includes(modelData[3])?"":"›"
                    onClicked:prefs.invoke(modelData[3])
                }
            }
            Label {
                visible:!prefs.query && prefs.section==="appearance"
                width:prefs.inner;wrapMode:Text.Wrap;topPadding:14*prefs.u;font.pixelSize:15*prefs.u
                text:"The clock and page status appear in the status bar. Full Screen hides the bar."
            }
            Column {
                visible:!prefs.query && prefs.section==="general"
                width:prefs.inner
                Label {text:"When Pallida starts";font.weight:Font.DemiBold;font.pixelSize:18*prefs.u;topPadding:18*prefs.u;bottomPadding:6*prefs.u}
                Repeater {
                    model:[["home","Home page","Use the address set above."],
                           ["recent","Most recent page","Open the last page in regular browsing history."],
                           ["blank","Blank tab","Start without loading a website."]]
                    Option {
                        required property var modelData
                        label:modelData[1];caption:modelData[2];value:""
                        checked:(prefs.shell.options.startup||"home")===modelData[0]
                        onClicked:if(!checked)prefs.panes.load("setStartup",modelData[0])
                    }
                }
                Label {
                    width:prefs.inner;wrapMode:Text.Wrap;topPadding:14*prefs.u;font.pixelSize:15*prefs.u
                    text:"The Home button always opens your home page. New tabs are blank."
                }
            }
            Label {visible:prefs.results.length===0;text:"No settings found. Try a different word.";width:prefs.inner;wrapMode:Text.Wrap}
            Row {
                visible:!!prefs.query && prefs.results.length>4
                Tool {title:"Previous settings";icon:"back";enabled:prefs.page>0;onTapped:{prefs.page--;if(prefs.panes.keyboardMode)prefs.focusOption()}}
                Label {width:prefs.inner-100*prefs.u;horizontalAlignment:Text.AlignHCenter;anchors.verticalCenter:parent.verticalCenter;text:"Page "+(prefs.page+1)}
                Tool {title:"Next settings";icon:"forward";enabled:(prefs.page+1)*4<prefs.results.length;onTapped:{prefs.page++;if(prefs.panes.keyboardMode)prefs.focusOption()}}
            }
        }
        Column {
            visible:!prefs.query && prefs.section==="developer" && !!prefs.shell.options.developer
            width:parent.width
            Option {
                height:40*prefs.u
                label:"Status Bar";symbol:"statusBar";value:prefs.shell.options.statusBar?"On":"Off"
                onClicked:prefs.invoke("statusBar")
            }
            Repeater {
                model:prefs.diagnostics
                Option {
                    required property var modelData
                    readonly property string op:modelData[3]
                    readonly property bool toggle:op.startsWith("show")
                    height:41*prefs.u
                    label:modelData[0];symbol:modelData[1]
                    caption:modelData[2]
                    value:toggle?(prefs.shell.options[op]?"On":"Off"):"›"
                    onClicked:if(toggle)prefs.panes.toggleDisplay(op);else prefs.invoke(op)
                }
            }
        }
        Column {
            visible:!prefs.query && prefs.section==="search"; width:parent.width
            Option {label:"Default search engine";symbol:"find";value:prefs.shell.provider+"  ›";onClicked:prefs.invoke("engines")}
            Label {text:"Address bar";font.weight:Font.DemiBold;font.pixelSize:18*prefs.u;topPadding:11*prefs.u;bottomPadding:4*prefs.u}
            Repeater {
                model:prefs.addressOptions
                Option {
                    required property var modelData
                    readonly property bool on:prefs.shell.options[modelData[2]]!==false
                    label:modelData[0];symbol:modelData[3];caption:modelData[1];value:on?"On":"Off"
                    onClicked:prefs.panes.load("setAddressOption",on?"off":"on",0,{name:modelData[2]})
                }
            }
        }
        Column {
            visible:!prefs.query && prefs.section==="privacy";width:parent.width
            Option {
                label:"Cookies and site data";symbol:"secure"
                caption:prefs.panes.settings.cookies===5?"Standard protection":prefs.panes.settings.cookies===1?"Block third-party cookies":prefs.panes.settings.cookies===2?"Block all cookies":"Custom protection"
                onClicked:prefs.invoke("cookies")
            }
            Option {label:"Clear browsing data";symbol:"history";caption:"Cookies, site data, cache or history";onClicked:prefs.invoke("clear")}
            Label {width:prefs.inner;wrapMode:Text.Wrap;topPadding:14*prefs.u;font.pixelSize:15*prefs.u;text:"Regular browsing can use up to 48 MiB of disk cache. Clearing history keeps your bookmarks and saved passwords."}
        }
        Column {
            visible:!prefs.query && prefs.section==="passwords";width:parent.width
            Option {
                label:"Ask to save passwords";symbol:"key";value:prefs.panes.settings.saving?"On":"Off"
                onClicked:prefs.panes.load("saving",prefs.panes.settings.key)
            }
            Option {
                label:"Autofill logins";enabled:!!prefs.panes.settings.saving;opacity:enabled?1:.62
                caption:enabled?"Fill saved usernames and passwords":"Turn on password saving to use autofill"
                value:enabled&&prefs.panes.settings.autofill?"On":"Off"
                onClicked:prefs.panes.load("autofill",prefs.panes.settings.key)
            }
            Option {label:"Saved passwords";symbol:"key";caption:"View and edit logins";onClicked:prefs.invoke("logins")}
        }
        Column {
            visible:!prefs.query && prefs.section==="downloads";width:parent.width;spacing:9*prefs.u
            Label {text:"Files and applications";font.weight:Font.DemiBold;font.pixelSize:18*prefs.u}
            Option {label:"Save files to";symbol:"folder";caption:prefs.panes.settings.download||"Downloads";value:"Browse…";onClicked:prefs.panes.open("destination")}
            Option {label:"Always ask where to save files";value:prefs.panes.settings.askWhere?"On":"Off";onClicked:prefs.panes.destination(prefs.panes.settings.download||"Downloads",!prefs.panes.settings.askWhere)}
            Label {text:"Downloads stay in Pallida’s private folder. When asking is on, choose a final folder as each download finishes.";width:prefs.inner;wrapMode:Text.Wrap;font.pixelSize:15*prefs.u;color:"#494944"}
            Option {label:"Open Downloads";symbol:"downloads";onClicked:prefs.panes.load("downloads")}
            Option {visible:!prefs.panes.importUnavailable;label:"Save as PDF";symbol:"print";caption:"My files · "+prefs.panes.folderLabel;onClicked:prefs.panes.load("folders")}
        }
        Label {text:prefs.panes.busy?"Working…":prefs.panes.alert;width:prefs.inner;visible:!!text;wrapMode:Text.Wrap;font.weight:Font.Medium}
    }
}
