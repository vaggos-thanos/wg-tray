import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC

Rectangle {
    id: root
    required property var backend
    color: light ? "#f8fafc" : "#141820"
    radius: 12
    implicitWidth: 380
    implicitHeight: Math.min(680, Math.max(190, mainColumn.implicitHeight+30))
    property bool keepOpen: backend.busy || formMode !== ""
    function resetPanel() { if(backend.installing)return;updatePage=false;closeForm(); selected="";showSettings=false;diagnosis=false }
    function openSettings() { if(backend.installing)return;updatePage=false;closeForm();selected=""; showSettings=true }
    function disconnectPrompt() { begin("all", "") }
    property string selected: ""
    property string formMode: ""
    property string formName: ""
    property string formPath: ""
    property string formText: ""
    property string formRev: ""
    property bool acknowledged: false
    property bool acceptSystemDns: false
    readonly property bool needsDnsChoice: !!editing && editing.routingMode.indexOf("apps-")===0 && /^\s*DNS\s*=/im.test(formText)
    onFormTextChanged: acceptSystemDns=false
    property bool updatePage: false
    property bool showSettings: false
    property bool light: backend.appearance==="Light" || (backend.appearance==="System" && systemPalette.window.hslLightness>0.5)
    SystemPalette { id: systemPalette }
    property color foreground: light ? "#131824" : "#f1f5fa"
    property color green: light ? "#007657" : "#65ebae"
    property color amber: light ? "#905200" : "#ffc953"
    property color muted: light ? "#4c5a68" : "#b5bfcb"
    property color line: light ? "#d2dbe1" : "#343b47"
    property color field: light ? "#e9eef2" : "#222934"
    property var tunnel: profile(selected)
    readonly property var editing: formMode==="edit" ? profile(formName) : null
    readonly property bool editActive: !!editing && editing.active
    readonly property bool editStale: formMode==="edit" && (!editing || !editing.managed || editing.blocked || editing.revision!==formRev)
    property bool home: !showSettings && !tunnel && formMode===""
    property bool detail: !showSettings && !!tunnel && formMode===""
    property bool more: false
    property bool diagnosis: false
    readonly property bool detailShown: visible && detail && !!Window.window && Window.window.visible
    readonly property string graphTunnel: visible && detail && backend.opened && backend.ready && tunnel && tunnel.active ? selected : ""
    property var frame: ({})
    readonly property var samples: frame.points || []
    onGraphTunnelChanged: frame=graphTunnel ? backend.graphFrame(graphTunnel,true) : ({})
    onTunnelChanged: if(graphTunnel)frame=backend.graphFrame(graphTunnel,false)
    Timer {
        interval: 1000
        repeat: true
        running: root.graphTunnel.length>0
        onTriggered: root.frame=backend.graphFrame(root.graphTunnel,true)
    }
    property var active: backend.profiles.filter(function(p){return p.active})
    property bool recent: backend.ready && active.some(function(p){return p.handshakeAge>=0 && p.handshakeAge<=180})
    property color tone: backend.error.length ? "#f47078" : !backend.ready ? amber : !active.length ? muted : recent ? green : amber
    property string status: {
        if(!backend.ready)return "Status unavailable"
        if(!active.length)return "Disconnected"
        if(active.length>1)return active.length+" active tunnels"
        if(!recent)return active[0].handshakeAge<0?"Waiting for handshake":"Handshake stale"
        if(active[0].routingMode==="apps-include")return active[0].appCount+" apps selected"
        return "Connected"
    }
    function total(key) { return active.reduce(function(n,p){return n+Number(p[key] || 0)},0) }
    function rate(n){return backend.formatBytes(Number(n||0))+"/s"}
    function flip(p) {
        if(!p.active && p.conflicts)begin("conflict",p.name)
        else backend.toggle(p.name,!p.active)
    }
    onSelectedChanged: more=false
    onFormModeChanged: scroll.contentItem.contentY=0
    onHomeChanged: scroll.contentItem.contentY=0
    component T: Text {
        color: root.foreground; font.pixelSize: 14; textFormat: Text.PlainText
        elide: Text.ElideRight; verticalAlignment: Text.AlignVCenter
    }
    component Line: Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: root.line }
    component Btn: QQC.AbstractButton {
        id: b
        property bool solid: false
        property bool flat: false
        property int fs: 14
        property color ink: solid ? (root.light?"white":"#0d2b20") : root.foreground
        implicitHeight: 38; implicitWidth: Math.max(32,contentItem.implicitWidth+14)
        opacity: enabled?1:0.45
        background: Rectangle {
            radius: 8; color: b.solid?root.green:b.hovered||b.down?root.field:"transparent"
            border.width: b.flat&&!b.activeFocus?0:1; border.color: b.activeFocus?root.green:b.solid?root.green:root.line
        }
        contentItem: T { text: b.text; color: b.ink; horizontalAlignment: Text.AlignHCenter; font.pixelSize: b.fs; font.weight: Font.DemiBold }
    }
    component Toggle: QQC.AbstractButton {
        id: control
        property bool value: false
        implicitWidth: 48; implicitHeight: 38; opacity: enabled?1:0.48
        Accessible.role: Accessible.CheckBox; Accessible.checked: value
        background: Rectangle {
            anchors.centerIn: parent; width: 43; height: 24; radius: 12
            color: control.value?root.green:root.light?"#909dad":"#48505e"
            border.color: control.activeFocus?root.foreground:"transparent"
            Rectangle { width: 18; height: 18; radius: 9; x: control.value?22:3; y:3; color:"white" }
        }
    }
    component Option: RowLayout {
        property string title
        property alias value: sw.value
        signal pressed()
        Layout.fillWidth: true
        T { text: parent.title; Layout.fillWidth: true }
        Toggle { id: sw; Accessible.name: parent.title; onClicked: parent.pressed() }
    }
    palette.text: foreground
    palette.buttonText: foreground
    palette.windowText: foreground
    palette.button: field
    palette.window: root.color
    palette.base: field
    palette.highlight: green
    palette.highlightedText: light?"white":"#101921"
    palette.placeholderText: muted
    function profile(name) {
        for (let i=0; i<backend.profiles.length; ++i)
            if (backend.profiles[i].name === name) return backend.profiles[i]
        return null
    }
    function begin(mode, name) {
        if(backend.installing)return
        updatePage=false
        backend.clearMessage()
        formMode=""; formName=name || ""; formMode=mode; formPath=""; formText=""; formRev=""; acknowledged=false
        showSettings=false
    }
    function closeForm() { formText=""; formRev=""; formPath=""; formName=""; formMode=""; acknowledged=false }
    function hasActiveAppRouting() {
        for(let i=0;i<backend.profiles.length;++i) {
            let p=backend.profiles[i]
            if(p.active && (p.routingMode==="apps-include" || p.routingMode==="apps-bypass"))return true
        }
        return false
    }
    function routingText(p) {
        if (p.routingMode === "networks-include") return "Private networks"
        if (p.routingMode === "networks-bypass") return "Network bypass"
        if (p.routingMode === "apps-include") return p.appCount+" apps only"
        if (p.routingMode === "apps-bypass") return p.appCount+" selected · bypass"
        return p.routingLabel === "original-full" ? "Full tunnel" : "Configured routes"
    }
    function statusColor(p) {
        if (p.blocked) return "#ff7777"
        if (!p.active) return root.muted
        return p.handshakeAge >= 0 && p.handshakeAge <= 180 ? root.green : root.amber
    }
    Connections {
        target: backend
        function onChanged() {
            if(root.selected&&!root.tunnel)root.selected=""
        }
        function onEditorLoaded(name, content, revision) {
            if(!backend.opened || !root.detail || root.selected!==name)return
            root.begin("edit", name)
            root.formText=content; root.formRev=revision
        }
        function onEditorSaved() { root.closeForm() }
    }
        QQC.ScrollView {
            id: scroll
            anchors.fill: parent; anchors.margins: 14
            clip: true
            contentWidth: availableWidth
            QQC.ScrollBar.horizontal.policy: QQC.ScrollBar.AlwaysOff
            ColumnLayout {
                id: mainColumn
                width: scroll.availableWidth
                spacing: 9
                RowLayout {
                    Layout.fillWidth: true; spacing: 9
                    Image { visible: root.home; Layout.preferredWidth: 38; Layout.preferredHeight: 38; source: backend.logoUrl; fillMode: Image.PreserveAspectFit }
                    Btn {
                        visible: !root.home;enabled:!backend.installing; text:"‹"; fs:30; flat:true; Accessible.name:"Back"
                        onClicked: { if(root.updatePage)root.updatePage=false;else if(root.formMode)root.closeForm(); else root.resetPanel() }
                    }
                    T {
                        Layout.fillWidth: true; font.bold: true; font.pixelSize: 20
                        text:root.formMode==="edit"?root.formName+".conf":root.updatePage?"Updates":root.showSettings?"Settings":root.formMode==="routing"?"Routing":root.formMode==="conflict"||root.formMode==="startupconflict"?"Routing conflict":root.formMode?"WG Tray":root.detail?root.selected:"WG Tray"
                    }
                    Btn { visible:root.home;text:"⚙";fs:23;ink:root.foreground;flat:true;Accessible.name:"Settings";onClicked:root.openSettings() }
                    Image { visible:root.updatePage;Layout.preferredWidth:33; Layout.preferredHeight:33;source:backend.logoUrl;fillMode:Image.PreserveAspectFit }
                    Toggle {
                        visible: root.detail; value: !!root.tunnel && root.tunnel.active
                        enabled: !!root.tunnel && root.tunnel.managed && !root.tunnel.blocked && backend.ready && !backend.busy
                        Accessible.name: "Switch "+root.selected
                        onClicked: root.flip(root.tunnel)
                    }
                }
                Rectangle {
                    visible: root.home; Layout.fillWidth:true; implicitHeight: ipBlock.implicitHeight+24
                    radius:12; color: Qt.tint(root.color,Qt.rgba(root.tone.r,root.tone.g,root.tone.b,0.09))
                    border.color:Qt.rgba(root.tone.r,root.tone.g,root.tone.b,0.28)
                    Canvas {
                        width: parent.width*0.48; height: parent.height-2; anchors.right: parent.right; y:1
                        property color tint: root.tone
                        onTintChanged:requestPaint()
                        onPaint:{
                            const ctx=getContext("2d");ctx.clearRect(0,0,width,height)
                            ctx.strokeStyle=tint;ctx.lineWidth=1
                            for(let i=0;i<12;i++){
                                let x=i*7
                                ctx.globalAlpha=0.07+i*0.012;ctx.beginPath()
                                ctx.moveTo(x,height);ctx.bezierCurveTo(x+20,height*0.5,x+65,height*0.78,x+76,0);ctx.stroke()
                            }
                        }
                    }
                    ColumnLayout {
                        id: ipBlock; anchors.left:parent.left;anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter;anchors.margins:15;spacing:4
                        RowLayout {
                            spacing:10; Layout.fillWidth:true
                            Rectangle { implicitWidth:12;implicitHeight:12;radius:6;color:root.tone }
                            T { text:root.status; Layout.fillWidth:true;font.pixelSize:19;font.bold:true }
                            Btn { visible:backend.location.enabled; flat:true; fs:18; text:"↻"; implicitHeight:26; Accessible.name:"Refresh public IP"; enabled:backend.location.canRefresh;onClicked:backend.location.refresh() }
                        }
                        RowLayout {
                            Layout.fillWidth:true
                            T { Layout.fillWidth:true; color:root.muted; text: !backend.location.enabled?"Public IP disabled":backend.maskIp?"Desktop IP   ••••••••":!backend.location.ip?backend.location.status:(backend.location.stale?"Last IP   ":"Desktop IP   ")+backend.location.ip; wrapMode:Text.WrapAnywhere }
                            Btn { visible:!backend.maskIp && backend.location.enabled; flat:true; implicitHeight:26; fs:19; text:"⧉"; Accessible.name:"Copy desktop IP"; enabled:!!backend.location.ip && !backend.location.stale;onClicked:backend.location.copyIp() }
                        }
                        RowLayout {
                            visible:backend.location.enabled && !backend.maskIp;Layout.fillWidth:true;spacing:8
                            Text { text:backend.location.flag; font.family:"Noto Color Emoji"; font.pixelSize:20 }
                            T { Layout.fillWidth:true; text:backend.location.stale?backend.location.status:backend.location.country; color:backend.location.stale?root.amber:root.foreground }
                        }
                    }
                }
                Rectangle {
                    id: offer
                    readonly property bool installed:backend.updateStage==="installed"
                    visible:root.home && (backend.updateAvailable||installed)
                    Layout.fillWidth:true;implicitHeight:61;radius:11
                    color:Qt.tint(root.color,Qt.rgba(1,0.72,0.03,0.10));border.color:root.light?"#cea350":"#876d26"
                    RowLayout {
                        anchors.fill:parent;anchors.margins:11;spacing:10
                        Rectangle {
                            implicitWidth:24;implicitHeight:24;radius:12;color:"#ffce48"
                            Text { anchors.centerIn:parent;color:"#271b05";font.pixelSize:17;font.bold:true;text:offer.installed?"✓":"!" }
                        }
                        ColumnLayout {
                            Layout.fillWidth:true;spacing:1
                            T { text:offer.installed?"Update installed":"Update available";font.pixelSize:16;font.bold:true; Layout.fillWidth:true }
                            T { text:"v0.5.7   →   v"+backend.nextVersion;color:root.muted; font.pixelSize:13; Layout.fillWidth:true }
                        }
                        QQC.AbstractButton {
                            id:updateAction
                            text:offer.installed?"Finish":backend.customChannel?"Source":"Update"
                            enabled:!backend.busy&&!backend.checkingUpdates
                            implicitWidth:88;implicitHeight:34
                            opacity:enabled?1:0.6
                            background:Rectangle {radius:9;color:updateAction.down?"#d9aa27":"#ffce48";border.color:updateAction.activeFocus?root.foreground:"transparent"}
                            contentItem:Text {text:updateAction.text;font.pixelSize:14;font.bold:true;color:"#271b05";horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter}
                            onClicked:{
                                root.openSettings()
                                root.updatePage=true
                                if(!offer.installed)backend.checkUpdates(true)
                            }
                        }
                    }
                }
                T { visible:root.home && backend.location.enabled && !backend.maskIp && root.hasActiveAppRouting(); Layout.fillWidth:true; color:root.muted; text:"Selected apps may use a different exit IP.";font.pixelSize:12;wrapMode:Text.Wrap }
                T { visible: !!backend.error; text:backend.error; color:root.light?"#a12034":"#ff8b93"; Layout.fillWidth:true; wrapMode:Text.Wrap }
                T { visible: !!backend.notice; text:backend.notice; color:root.green; Layout.fillWidth:true; wrapMode:Text.Wrap }
                RowLayout {
                    visible:root.home; Layout.fillWidth:true
                    T { text:"Tunnels";font.pixelSize:17;font.bold:true; Layout.fillWidth:true }
                    Btn { text:"Import"; flat:true;ink:root.muted; enabled:!backend.busy;onClicked:root.begin("import","") }
                    Btn { text:"+";flat:true;fs:24; Accessible.name:"New tunnel";enabled:!backend.busy; onClicked:{root.begin("new","");root.formText="[Interface]\nPrivateKey = \nAddress = \n\n[Peer]\nPublicKey = \nAllowedIPs = \nEndpoint = \n"} }
                }
                T { visible:root.home && backend.ready && !backend.profiles.length; text:"Import or create your first tunnel."; color:root.muted; Layout.fillWidth:true }
                ColumnLayout {
                    Layout.fillWidth:true;spacing:0;visible:root.home
                    Repeater {
                        model: root.home ? backend.profiles : []
                        delegate: Item {
                            id: rowCard
                            required property var modelData
                            property var p: modelData
                            Layout.fillWidth:true;implicitHeight:66
                            Rectangle { width:parent.width;height:1;color:root.line }
                            RowLayout {
                                anchors.fill: parent; spacing:8
                                T { Layout.preferredWidth:30; horizontalAlignment: Text.AlignHCenter; font.pixelSize:23; color:root.statusColor(rowCard.p);text:rowCard.p.routingMode.startsWith("apps-")?"⌂":rowCard.p.routingLabel==="original-full"?"◎":"⇄" }
                                Item {
                                    Layout.fillWidth:true;Layout.fillHeight:true
                                    ColumnLayout {
                                        anchors.verticalCenter:parent.verticalCenter;width:parent.width;spacing:2
                                        T { Layout.fillWidth:true;text:rowCard.p.name;font.bold:true;font.pixelSize:16 }
                                        RowLayout {
                                            Layout.fillWidth:true;spacing:5
                                            T { Layout.maximumWidth:Math.max(75,rowCard.width-150-icons.count*23); text:rowCard.p.blocked?"Unsafe permissions":!rowCard.p.managed?"External · read only":root.routingText(rowCard.p);font.pixelSize:13;color:root.muted }
                                            Repeater {
                                                id: icons
                                                model:backend.opened && rowCard.p.ownsApps && rowCard.p.appCount?backend.appIcons(rowCard.p.name):[]
                                                Image { required property string modelData; source:modelData;Layout.preferredWidth:18;Layout.preferredHeight:18;fillMode:Image.PreserveAspectFit }
                                            }
                                        }
                                    }
                                    MouseArea { anchors.fill: parent;cursorShape:Qt.PointingHandCursor;onClicked:root.selected=rowCard.p.name }
                                }
                                Toggle {
                                    value:rowCard.p.active;Accessible.name:"Switch "+rowCard.p.name
                                    enabled:backend.ready && !backend.busy && rowCard.p.managed && !rowCard.p.blocked
                                    onClicked:root.flip(rowCard.p)
                                }
                                Btn { text:"›";fs:26;flat:true;ink:root.muted;Accessible.name:"Details "+rowCard.p.name;onClicked:root.selected=rowCard.p.name }
                            }
                        }
                    }
                    Line {}
                }
                RowLayout {
                    visible:root.home;Layout.fillWidth:true;spacing:16
                    T { Layout.fillWidth:true; text:backend.busy&&!backend.ready?"Checking…":!backend.ready?"Unavailable":"↓  "+root.rate(root.total("rxRate"))+"     ↑  "+root.rate(root.total("txRate"));color:root.muted;font.pixelSize:13 }
                    T { text:"v0.5.7";color:root.muted;font.pixelSize:12 }
                }
                ColumnLayout {
                    id: details
                    property var p: root.tunnel
                    visible:root.detail; Layout.fillWidth:true;spacing:9
                    Rectangle {
                        radius:12;Layout.fillWidth:true;implicitHeight:140
                        property color tint: details.p?root.statusColor(details.p):root.muted
                        color:Qt.tint(root.color,Qt.rgba(tint.r,tint.g,tint.b,0.09));border.color:Qt.rgba(tint.r,tint.g,tint.b,0.32)
                        ColumnLayout {
                            anchors.fill:parent;anchors.margins:14
                            RowLayout {
                                Rectangle { width:11;height:11;radius:6;color:details.p?root.statusColor(details.p):root.muted }
                                T { Layout.fillWidth:true; font.bold:true;font.pixelSize:17;text:!backend.ready?"Status unavailable":!details.p||!details.p.active?"Disconnected":details.p.handshakeAge<0?"No handshake":details.p.handshakeAge>180?"Handshake stale":"Connected" }
                                T { text:details.p&&details.p.active?backend.formatDuration(details.p.uptime):"";color:root.muted }
                            }
                            Canvas {
                                id:graph;objectName:"trafficGraph";Layout.fillWidth:true;Layout.fillHeight:true
                                property var points:root.samples
                                property color tint: root.green
                                onPointsChanged:requestPaint()
                                onVisibleChanged:if(visible)requestPaint()
                                onAvailableChanged:if(available)requestPaint()
                                onWidthChanged:requestPaint()
                                onHeightChanged:requestPaint()
                                onTintChanged:requestPaint()
                                onPaint:{
                                    const c=getContext("2d");c.clearRect(0,0,width,height)
                                    if(!points.length || width<8 || height<12)return
                                    const top=Math.max(1,Math.max.apply(null,points))*1.15
                                    c.globalAlpha=1
                                    c.fillStyle=tint
                                    if(points.length===1){
                                        c.beginPath()
                                        c.arc(width-4,height-4-(height-9)*points[0]/top,3,0,Math.PI*2)
                                        c.fill()
                                        return
                                    }
                                    c.beginPath()
                                    for(let i=0;i<points.length;i++){
                                        let x=width*i/(points.length-1),y=height-3-(height-7)*points[i]/top
                                        if(i)c.lineTo(x,y);else c.moveTo(x,y)
                                    }
                                    c.strokeStyle=tint;c.globalAlpha=1;c.lineWidth=2;c.stroke()
                                    c.lineTo(width,height);c.lineTo(0,height);c.closePath();c.globalAlpha=0.15;c.fillStyle=tint;c.fill()
                                }
                                T { anchors.centerIn:parent;visible:!root.samples.length;text:!backend.ready?"Counters unavailable":details.p&&details.p.active?"Reading counters…":"No live traffic";color:root.muted;font.pixelSize:12 }
                            }
                            RowLayout {
                                T { Layout.fillWidth:true;text:"↓  "+root.rate(root.samples.length?root.frame.rxRate:details.p?details.p.rxRate:0) }
                                T { Layout.fillWidth:true;text:"↑  "+root.rate(root.samples.length?root.frame.txRate:details.p?details.p.txRate:0) }
                            }
                        }
                    }
                    RowLayout {
                        T { Layout.fillWidth:true;text:"Last handshake" }
                        T { text:details.p&&details.p.handshakeAge>=0?backend.formatDuration(details.p.handshakeAge)+" ago":"None";color:root.muted }
                    }
                    Line {}
                    T {
                        Layout.fillWidth:true;wrapMode:Text.Wrap;color:root.amber
                        visible:!!details.p && details.p.routingMode.indexOf("apps-")===0 && details.p.active && details.p.ownsApps===true && !details.p.appScopeReady
                        text:"App rules need a refresh. Quit selected apps, reconnect this tunnel, then reopen apps."
                    }
                    T {
                        Layout.fillWidth:true;wrapMode:Text.Wrap;color:root.muted; font.pixelSize:13
                        visible:!!details.p && details.p.routingMode.indexOf("apps-")===0 && details.p.hasProfileDns===true
                        text:"Profile DNS is saved but inactive in app mode."
                    }
                    Btn { Layout.fillWidth:true;text:"Routing   ·   "+(details.p?root.routingText(details.p):"")+"   ›";enabled:!!details.p&&details.p.managed&&!details.p.blocked&&!backend.busy;onClicked:root.begin("routing",root.selected) }
                    Btn {
                        objectName:"editConfig"
                        Layout.fillWidth:true; text:"Edit config   ›"
                        enabled:backend.ready && !!details.p && details.p.managed && !details.p.blocked && !backend.busy
                        onClicked:backend.edit(root.selected)
                    }
                    Option {
                        title:details.p&&details.p.routingMode.startsWith("apps-")?"Start at login":"Start at boot"
                        value:!!details.p && details.p.autostart
                        enabled:!!details.p&&details.p.managed&&details.p.autostartSupported&&!details.p.blocked&&!backend.busy
                        onPressed:{if(!value && details.p.startupConflicts)root.begin("startupconflict",root.selected);else backend.autostart(root.selected,!value)}
                    }
                    T { visible:!!details.p&&!!details.p.conflicts;text:details.p?"Conflict with "+details.p.conflicts:"";color:root.amber;Layout.fillWidth:true;wrapMode:Text.Wrap }
                    T { visible:!!details.p&&!!details.p.hooks;text:"Contains root-executed wg-quick hooks";color:root.amber;Layout.fillWidth:true;wrapMode:Text.Wrap }
                    T { visible:!!details.p&&!!details.p.legacyRouting;text:"Legacy split routing. Disconnect and save routing again to migrate.";color:root.amber;Layout.fillWidth:true;wrapMode:Text.Wrap }
                    Btn { Layout.fillWidth:true; text:root.more?"Hide configuration  ∧":"Configuration  ›";onClicked:root.more=!root.more }
                    ColumnLayout {
                        visible:root.more;Layout.fillWidth:true
                        Repeater {
                            model:details.p?[
                                ["Tunnel IP",backend.maskIp?"Hidden":details.p.addresses||"—"],
                                ["Peers",details.p.handshaken+" / "+details.p.peers+" handshaken"],
                                ["Downloaded",backend.formatBytes(Number(details.p.rx||0))],
                                ["Uploaded",backend.formatBytes(Number(details.p.tx||0))],
                                ["Observed uptime",details.p.active?backend.formatDuration(details.p.uptime):"—"],
                                ["Endpoint",backend.maskIp?"Hidden":details.p.endpoints||"—"],
                                ["Allowed IPs",backend.maskIp?"Hidden":details.p.routes||"—"]]:[]
                            delegate:RowLayout {
                                required property var modelData
                                Layout.fillWidth:true
                                T { Layout.preferredWidth:116;text:modelData[0];font.pixelSize:12;color:root.muted }
                                T { Layout.fillWidth:true;text:modelData[1];font.pixelSize:12;horizontalAlignment:Text.AlignRight;wrapMode:Text.WrapAnywhere }
                            }
                        }
                        RowLayout {
                            enabled:!!details.p&&details.p.managed&&!details.p.blocked&&!backend.busy
                            Btn { text:"Export";Layout.fillWidth:true;onClicked:root.begin("export",root.selected) }
                            Btn { text:"Delete";Layout.fillWidth:true;enabled:!!details.p&&!details.p.active&&!details.p.autostart;onClicked:root.begin("delete",root.selected) }
                        }
                    }
                    Btn { text:"↻   Reconnect";Layout.fillWidth:true;visible:!!details.p&&details.p.active&&details.p.managed;enabled:backend.ready&&!backend.busy&&!!details.p&&!details.p.blocked;onClicked:root.begin("reconnect",root.selected) }
                }
                Loader {
                    Layout.fillWidth: true; active: root.formMode==="routing" && root.profile(root.formName)!==null
                    visible: active
                    sourceComponent: RoutingEditor {
                        controller: backend
                        profile: root.profile(root.formName)
                        foreground: root.foreground
                        accent: root.green
                        warning: root.amber
                        onCloseRequested: root.closeForm()
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true; visible: root.formMode!=="" && root.formMode!=="routing"; spacing: 7
                    QQC.Label { visible:root.formMode!=="edit"&&root.formMode!=="conflict"&&root.formMode!=="startupconflict"; textFormat: Text.PlainText; text: ({"reconnect":"Reconnect tunnel","new":"Create profile","edit":"Edit profile","import":"Import configuration","export":"Export configuration","delete":"Delete profile","all":"Disconnect managed tunnels","conflict":"Possible routing conflict","startupconflict":"Startup routing conflict"})[root.formMode]||""; font.bold: true; font.pixelSize: 16 }
                    QQC.TextField { Layout.fillWidth: true; visible: root.formMode==="new"||root.formMode==="import"; placeholderText: "Interface name (1–15 characters)"; text: root.formName; onTextEdited: root.formName=text }
                    QQC.TextField { Layout.fillWidth: true; visible: root.formMode==="import"||root.formMode==="export"; placeholderText: "/home/user/Downloads/profile.conf"; text: root.formPath; onTextEdited: root.formPath=text }
                    T {
                        Layout.fillWidth:true; visible:!!root.editing
                        wrapMode:Text.Wrap; font.pixelSize:13
                        color:root.editStale||root.editActive?root.amber:root.muted
                        text:root.editStale?"Profile changed. Reopen Edit config before saving.":
                             root.editActive?"Disconnect to save. Your draft will stay here. Traffic may use the regular network.":
                             root.editing&&root.editing.routingMode!=="original"?"Editing the original config. Saved routing and app selections will be kept.":"This configuration contains private keys."
                    }
                    Loader {
                        id: configLoader
                        active:root.formMode==="new"||root.formMode==="edit"
                        visible:active; Layout.fillWidth:true; Layout.preferredHeight:245
                        sourceComponent: QQC.ScrollView {
                            clip:true
                            QQC.ScrollBar.horizontal.policy:QQC.ScrollBar.AlwaysOff
                            QQC.TextArea {
                                objectName:"configDraft"
                                textFormat:TextEdit.PlainText
                                text:root.formText
                                onTextChanged:if(configLoader.active){root.formText=text;root.acknowledged=false}
                                font.family:"monospace";font.pixelSize:12
                                wrapMode:TextEdit.Wrap;selectByMouse:true
                                inputMethodHints:Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                                placeholderText:"WireGuard configuration"
                                background:Rectangle {color:root.field;radius:8;border.color:root.line}
                            }
                        }
                    }
                    QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; visible: root.formMode==="reconnect"||root.formMode==="delete"||root.formMode==="all"||root.formMode==="conflict"||root.formMode==="startupconflict"||root.formMode==="export"; wrapMode: Text.Wrap; color:root.formMode==="conflict"||root.formMode==="startupconflict"?root.amber:root.foreground; text: root.formMode==="reconnect"?"Reconnect "+root.formName+"? Traffic may use the regular network during restart.":root.formMode==="delete"?"Permanently remove "+root.formName+".conf?":root.formMode==="all"?"Disconnect all managed active tunnels? External interfaces are not modified.":root.formMode==="conflict"?"Starting "+root.formName+" may conflict with "+((root.profile(root.formName)||{}).conflicts||"another route")+". Traffic could use the wrong tunnel.":root.formMode==="startupconflict"?"Starting "+root.formName+" may conflict with "+((root.profile(root.formName)||{}).startupConflicts||"another startup profile")+". Review startup order.":"Export contains private keys. Existing files are never overwritten." }
                    T {
                        Layout.fillWidth:true; visible:root.needsDnsChoice
                        color:root.amber; wrapMode:Text.Wrap; font.pixelSize:13
                        text:"App routing keeps profile DNS inactive. System DNS requests may go outside the VPN."
                    }
                    QQC.CheckBox {
                        objectName:"allowStoredDns"
                        visible:root.needsDnsChoice && !root.editActive
                        text:"Keep DNS for other routing modes"
                        checked:root.acceptSystemDns
                        onToggled:root.acceptSystemDns=checked
                    }
                    QQC.CheckBox { Layout.fillWidth: true; visible: !root.editActive && (root.formMode==="new"||root.formMode==="edit"||root.formMode==="import"); text: "I trust this config and any root hooks"; checked: root.acknowledged; onToggled: root.acknowledged=checked }
                    RowLayout {
                        Layout.fillWidth: true
                        Btn { text: "Cancel"; onClicked: root.closeForm() }
                        Item { Layout.fillWidth: true }
                        Btn {
                            visible:root.editActive;objectName:"disconnectForEdit"
                            enabled:backend.ready&&!backend.busy&&!root.editStale
                            text:"Disconnect";ink:root.amber
                            onClicked:backend.toggle(root.formName,false)
                        }
                        Btn {
                            visible:!root.editActive
                            objectName:"formApply"
                            solid:true
                            text: ({"reconnect":"Reconnect","new":"Create","edit":"Save","import":"Import","export":"Export","delete":"Delete","all":"Disconnect","conflict":"Connect anyway","startupconflict":"Enable anyway"})[root.formMode]||"Apply"
                            enabled: !backend.busy && !root.editStale && !root.editActive && (!root.needsDnsChoice || root.acceptSystemDns) && (root.formMode!=="edit"||backend.ready) && (!(root.formMode==="new"||root.formMode==="edit"||root.formMode==="import")||root.acknowledged)
                            onClicked: {
                                let m=root.formMode, n=root.formName, path=root.formPath
                                if (m==="reconnect") {root.closeForm();backend.reconnect(n)}
                                else if (m==="new") backend.create(n,root.formText)
                                else if (m==="edit") backend.save(n,root.formText,root.formRev,root.needsDnsChoice && root.acceptSystemDns)
                                else if (m==="import") backend.importFile(n,path)
                                else if (m==="export") { backend.exportFile(n,path); root.closeForm() }
                                else if (m==="delete") { backend.remove(n); root.closeForm() }
                                else if (m==="all") { backend.disconnectAll(); root.closeForm() }
                                else if (m==="conflict") { backend.toggle(n,true); root.closeForm() }
                                else if (m==="startupconflict") { backend.autostart(n,true); root.closeForm() }
                            }
                        }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth:true;visible:root.showSettings&&!root.updatePage&&root.formMode==="";spacing:8
                    Btn { Layout.fillWidth:true;text:"Theme   ·   "+backend.appearance+"   ›"; onClicked: backend.appearance=backend.appearance==="Dark"?"Light":backend.appearance==="Light"?"System":"Dark" }
                    Option {title:"Show public IP";value:backend.location.enabled;onPressed:backend.location.enabled=!value}
                    T { Layout.fillWidth:true;wrapMode:Text.Wrap;text:"ip-api.com sees the desktop IP over HTTP. App traffic can use another exit.";font.pixelSize:12;color:root.muted }
                    Option {title:"Hide IP on screen";value:backend.maskIp;onPressed:backend.maskIp=!value}
                    Line {}
                    RowLayout {
                        T { text:"Refresh while open (s)";Layout.fillWidth:true }
                        QQC.SpinBox { from:2;to:30;value:backend.refreshSeconds;onValueModified:backend.refreshSeconds=value }
                    }
                    Btn { Layout.fillWidth:true;text:"Diagnostics   "+(root.diagnosis?"∧":"›");onClicked:root.diagnosis=!root.diagnosis }
                    T { Layout.fillWidth:true;visible:root.diagnosis;wrapMode:Text.Wrap;color:root.muted;font.pixelSize:13
                        text:"wg-quick · "+(backend.ready?backend.activeCount+" active / "+backend.profiles.length+" profiles":"Status unavailable")+"\nIP lookup · "+backend.location.status+"\nProfiles · /etc/wireguard" }
                    Line {}
                    T { text:"WG Tray 0.5.7";font.bold:true;font.pixelSize:17 }
                    Btn { Layout.fillWidth:true;solid:backend.updateAvailable;text:backend.updateAvailable?"Update to "+backend.nextVersion+"   ›":backend.updateStage==="installed"?"Update installed   ›":"Updates   ›"
                        onClicked:{root.updatePage=true;if(backend.updateStage==="idle")backend.checkUpdates(false)} }
                    Btn { Layout.fillWidth:true;visible:backend.activeCount>0;text:"Disconnect managed tunnels…";enabled:!backend.busy;onClicked:root.disconnectPrompt() }
                }
                ColumnLayout {
                    id: updates
                    Layout.fillWidth:true;visible:root.showSettings && root.updatePage;spacing:12
                    readonly property string stage:backend.updateStage
                    readonly property bool done:stage==="installed"
                    readonly property bool progress:backend.installing
                    readonly property bool failed:stage==="error"
                    readonly property color ink:failed?root.amber:root.green
                    Rectangle {
                        Layout.fillWidth:true;implicitHeight:92;radius:12
                        color:Qt.tint(root.color,Qt.rgba(updates.ink.r,updates.ink.g,updates.ink.b,0.09))
                        border.color:Qt.rgba(updates.ink.r,updates.ink.g,updates.ink.b,0.28)
                        Canvas {
                        width: parent.width*0.48; height: parent.height-2; anchors.right: parent.right; y:1
                        property color tint: updates.ink
                        onTintChanged:requestPaint()
                        onPaint:{
                            const ctx=getContext("2d");ctx.clearRect(0,0,width,height)
                            ctx.strokeStyle=tint;ctx.lineWidth=1
                            for(let i=0;i<12;i++){
                                let x=i*7
                                ctx.globalAlpha=0.07+i*0.012;ctx.beginPath()
                                ctx.moveTo(x,height);ctx.bezierCurveTo(x+20,height*0.5,x+65,height*0.78,x+76,0);ctx.stroke()
                            }
                        }
                    }
                        RowLayout {
                            anchors.fill:parent;anchors.margins:14;spacing:12
                            Rectangle {
                                implicitWidth:36;implicitHeight:36;radius:18
                                color:"transparent";border.width:2;border.color:updates.ink
                                T { anchors.centerIn:parent;font.pixelSize:21;color:updates.ink
                                    text:updates.failed?"!":backend.checkingUpdates?"…":backend.updateAvailable?"↓":updates.stage==="idle"?"↻":"✓" }
                            }
                            ColumnLayout {
                                Layout.fillWidth:true;spacing:3
                                T { Layout.fillWidth:true;font.pixelSize:18;font.bold:true
                                    text:updates.failed?"Update failed":updates.done?"Update installed":updates.progress?(backend.customChannel?"Downloading":"Installing update"):backend.updateAvailable?"Update available":updates.stage==="current"?"Up to date":updates.stage==="saved"?"Download verified":backend.checkingUpdates?"Checking…":"WG Tray updates" }
                                T { Layout.fillWidth:true;color:root.muted; text:"WG Tray   "+(updates.done?backend.nextVersion:"0.5.7"+(backend.nextVersion?"   →   "+backend.nextVersion:"")) }
                            }
                        }
                    }
                    Line {}
                    ColumnLayout {
                        Layout.fillWidth:true;visible:!updates.progress&&!updates.done;spacing:10
                        RowLayout { T { Layout.fillWidth:true;text:"Platform" } T { text:"Fedora 44 · x64";color:root.muted } }
                        Line {}
                        RowLayout { T { Layout.fillWidth:true;text:"Channel" } T { text:backend.customChannel?"Custom · source only":"Stable";color:root.muted } }
                        Line {}
                        Option { title:"Check every 15 minutes";value:backend.autoUpdates;onPressed:backend.autoUpdates=!value }
                    }
                    ColumnLayout {
                        Layout.fillWidth:true;visible:updates.progress||updates.done;spacing:12
                        Repeater {
                            model:backend.customChannel?["Download source","Verify signature and SHA-256"]:updates.done?["Package verified","Installed version confirmed"]:["Download package","Verify signature and SHA-256",updates.stage==="approval"?"Administrator approval":"Install package"]
                            delegate: RowLayout {
                                required property int index
                                required property string modelData
                                readonly property int step:updates.done?3:updates.stage==="download"?0:updates.stage==="verify"?1:2
                                T { text:index<parent.step?"✓":index===parent.step?"●":"○";color:index<=parent.step?root.green:root.muted;font.pixelSize:18;Layout.preferredWidth:24 }
                                T { Layout.fillWidth:true;text:modelData;color:index<=parent.step?root.foreground:root.muted }
                            }
                        }
                        Rectangle {
                            Layout.fillWidth:true;implicitHeight:7;visible:updates.progress;radius:4;color:root.field
                            Rectangle {
                                height:parent.height;radius:4;color:root.green
                                width:parent.width*(updates.stage==="download"?0.1:updates.stage==="verify"?0.35:updates.stage==="approval"?0.66:0.8)
                            }
                        }
                    }
                    T {
                        Layout.fillWidth:true;wrapMode:Text.Wrap;font.pixelSize:13;color:updates.failed?root.amber:root.muted
                        text:updates.done&&backend.updateMessage==="Update installed"?"Reload Plasma now? Your desktop panel will briefly disappear. Choose Later to keep working.":backend.updateAvailable?(backend.customChannel?"Custom channels support source downloads only.":"Administrator approval required. Profiles are kept."):backend.updateMessage||"Check the signed release channel."
                    }
                    Btn {
                        visible:!updates.progress;Layout.fillWidth:true;solid:true
                        text:updates.done?"Reload Plasma":backend.updateAvailable?(backend.customChannel?"Download source":"Download & install"):updates.failed?"Retry":"Check for updates"
                        enabled:!backend.checkingUpdates&&(!(backend.updateAvailable||updates.done)||!backend.busy)
                        onClicked:{if(updates.done)backend.restartUpdated();else backend.checkUpdates(backend.updateAvailable)}
                    }
                    Btn { Layout.fillWidth:true;visible:updates.done;flat:true;text:"Later";onClicked:root.resetPanel() }
                }
            }
        }
}
