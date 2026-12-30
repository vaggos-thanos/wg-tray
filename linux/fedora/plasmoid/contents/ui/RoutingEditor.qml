import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC

ColumnLayout {
    id: editor
    required property var controller
    required property var profile
    property color foreground: "#e4e9ef"
    property color accent: "#32b96c"
    property color warning: "#e4a63d"
    property string revision: ""
    property string kind: "original"
    property string direction: "include"
    property string ruleText: ""
    property var installed: []
    property var chosen: []
    property var saved: []
    property string originalMode: ""
    readonly property bool listOnly: isApps && !!profile && profile.ownsApps === true &&
        profile.revision === revision && !profile.routingError && originalMode === profile.routingMode &&
        originalMode === "apps-" + direction
    readonly property bool canEditList: !!profile && !controller.busy && (!profile.active || (listOnly && profile.appScopeReady))
    readonly property bool dirty: chosen.length!==saved.length || chosen.some(function(id){return saved.indexOf(id)<0})
    readonly property bool validList: chosen.length<=128 && chosen.every(function(id){return installed.some(function(a){return a.id===id && a.eligible})})
    function applyList(){
        if(!canEditList || !listOnly || !validList) return false
        if(!dirty) return true
        if(!controller.saveApps(profile.name,originalMode,revision,saved,chosen))return false
        saved=chosen.slice()
        return true
    }
    property string searchText: ""
    property bool appsLoaded: false
    readonly property bool locked: !profile || profile.active || controller.busy
    readonly property bool isApps: kind === "apps"
    readonly property bool needsDnsChoice: isApps && !listOnly && !!profile && profile.hasProfileDns===true
    property bool acceptSystemDns: false
    onNeedsDnsChoiceChanged: acceptSystemDns=false
    readonly property var filtered: installed.filter(function(a) {
        return (a.name+" "+a.id+" "+a.source).toLowerCase().indexOf(searchText.toLowerCase()) >= 0
    })
    signal closeRequested()
    spacing: 8

    function loadApps() {
        if (!appsLoaded) {
            installed=controller.installedApps()
            appsLoaded=true
        }
    }
    function selected(id) { return chosen.indexOf(id)>=0 }
    function choose(id,on) {
        let copy=chosen.slice()
        let at=copy.indexOf(id)
        if(on && at<0) copy.push(id)
        if(!on && at>=0) copy.splice(at,1)
        chosen=copy
    }
    Component.onCompleted: {
        if(!profile) return
        revision=profile.revision
        const m=profile.routingMode || "original"
        originalMode=m
        kind=m.indexOf("networks-")===0 ? "networks" : m.indexOf("apps-")===0 ? "apps" : "original"
        direction=m.endsWith("bypass") ? "bypass" : "include"
        ruleText=(profile.routingRules || "").replace(/,\s*/g,"\n")
        saved=controller.selectedApps(profile.name)
        chosen=saved.slice()
        if(isApps)loadApps()
    }
    component Segment: QQC.AbstractButton {
        id: choice
        property bool selected: false
        Layout.fillWidth: true
        implicitWidth: 75
        implicitHeight: 36
        opacity: enabled || selected ? 1 : 0.55
        background: Rectangle {
            radius: 8
            color: choice.selected ? editor.accent : choice.hovered ? editor.palette.base : "transparent"
            border.color: choice.activeFocus || choice.selected ? editor.accent : editor.palette.mid
        }
        contentItem: Text {
            text: choice.text
            color: choice.selected ? (editor.accent.hslLightness<0.45 ? "white" : "#0d241c") : editor.foreground
            font.pixelSize: 13; font.bold: true
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
        }
    }
    QQC.Label { Layout.fillWidth:true; text: editor.profile ? editor.profile.name : ""; font.bold:true; font.pixelSize:16; textFormat:Text.PlainText; elide:Text.ElideRight }
    QQC.Label {
        Layout.fillWidth: true; visible: !!editor.profile && !!editor.profile.routingError
        text: editor.profile ? editor.profile.routingError || "" : ""; color: editor.warning; wrapMode: Text.Wrap; textFormat: Text.PlainText
    }
    QQC.Label {
        Layout.fillWidth: true; visible: !!editor.profile && editor.profile.active
        text: editor.listOnly ? "VPN stays on. Changes apply to new launches." : "Disconnect before changing routing mode or networks."
        color: editor.warning; wrapMode: Text.Wrap
    }
    RowLayout {
        Layout.fillWidth: true; spacing: 5; visible: !!editor.profile && !editor.profile.active
        Segment { text: "Original"; selected: editor.kind==="original"; enabled: !editor.locked; onClicked: editor.kind="original" }
        Segment { text: "Networks"; selected: editor.kind==="networks"; enabled: !editor.locked; onClicked: editor.kind="networks" }
        Segment { text: "Apps"; selected: editor.isApps; enabled: !editor.locked; onClicked: { editor.kind="apps"; editor.loadApps() } }
    }
    QQC.Label { Layout.fillWidth: true; visible: editor.kind==="original"; text: "Use the original AllowedIPs and routing. Restores the configuration without expanding its permitted networks."; wrapMode: Text.Wrap; opacity: 0.8; font.pixelSize: 12 }
    RowLayout {
        Layout.fillWidth: true; visible: editor.kind!=="original"; spacing: 5
        Segment { text: "Include in VPN"; selected: editor.direction==="include"; enabled: !editor.locked; onClicked: editor.direction="include" }
        Segment { text: "Bypass VPN"; selected: editor.direction==="bypass"; enabled: !editor.locked; onClicked: editor.direction="bypass" }
    }
    ColumnLayout {
        Layout.fillWidth: true; visible: editor.kind==="networks"; spacing: 4
        QQC.Label { Layout.fillWidth: true; text: "IP / networks (one per line)"; font.bold: true }
        QQC.TextArea { Layout.fillWidth: true; Layout.preferredHeight: 125; text: editor.ruleText; onTextChanged: editor.ruleText=text; readOnly: editor.locked; placeholderText: "192.168.123.0/24\n10.200.0.0/24\n2001:db8::/32"; font.family: "monospace"; wrapMode: TextEdit.Wrap }
        QQC.Label { Layout.fillWidth: true; text: editor.direction==="include" ? "Only matching destinations within the original AllowedIPs use this tunnel." : "These destinations bypass this tunnel. Add explicit LAN CIDRs here; another active VPN may still route them."; wrapMode: Text.Wrap; opacity: 0.8; font.pixelSize: 12 }
    }
    ColumnLayout {
        Layout.fillWidth: true; visible: editor.isApps; spacing: 5
        RowLayout {
            Layout.fillWidth: true
            QQC.Label { Layout.fillWidth:true; text: "Selected apps · " + editor.chosen.length; font.bold:true }
            QQC.ToolButton { id: manual; text: checked ? "Hide path" : "+ Executable"; checkable:true; enabled: editor.canEditList }
        }
        RowLayout {
            Layout.fillWidth: true; visible: manual.checked
            QQC.TextField { id: manualPath; Layout.fillWidth: true; placeholderText: "/path/to/app or AppImage"; enabled: editor.canEditList }
            QQC.Button { text: "Add"; enabled: editor.canEditList && manualPath.text.length>0; onClicked: if(editor.controller.addManualApp(manualPath.text)){manualPath.clear();editor.installed=editor.controller.installedApps();manual.checked=false;editor.searchText=""} }
        }
        QQC.TextField { Layout.fillWidth:true; implicitHeight:36; placeholderText:"Search installed applications…"; text:editor.searchText; onTextEdited:editor.searchText=text }
        ListView {
            Layout.fillWidth: true; Layout.preferredHeight: Math.min(205,Math.max(45,editor.filtered.length*48))
            clip: true; model: editor.filtered
            QQC.ScrollBar.vertical: QQC.ScrollBar { policy: QQC.ScrollBar.AsNeeded }
            delegate: RowLayout {
                required property var modelData
                width: ListView.view.width; height: 48; spacing: 4
                Rectangle {
                    Layout.preferredWidth: 30; Layout.preferredHeight: 30; radius: 7
                    color: appIcon.status===Image.Ready ? "transparent" : editor.palette.base
                    Text { anchors.centerIn:parent; visible:appIcon.status!==Image.Ready; color:editor.foreground; text:modelData.name.charAt(0).toUpperCase(); font.bold:true }
                    Image { id:appIcon; anchors.fill:parent; source:modelData.icon || ""; fillMode:Image.PreserveAspectFit; asynchronous:true }
                }
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 0
                    QQC.Label { Layout.fillWidth: true; text: modelData.name; textFormat: Text.PlainText; elide: Text.ElideRight }
                    QQC.Label { Layout.fillWidth: true; text: modelData.eligible ? modelData.source : modelData.source+" · Unavailable"; color: modelData.eligible ? editor.foreground : editor.warning; opacity: 0.85; textFormat: Text.PlainText; elide: Text.ElideRight; font.pixelSize: 12 }
                    QQC.ToolTip.visible: reasonHover.hovered && !modelData.eligible
                    QQC.ToolTip.text: modelData.reason
                    HoverHandler { id: reasonHover }
                }
                QQC.ToolButton {
                    text: editor.dirty ? "Apply + run" : "Run"; font.pixelSize: 12
                    visible: editor.selected(modelData.id)
                    enabled: editor.listOnly && editor.canEditList && editor.profile.active && editor.validList && modelData.eligible
                    onClicked: { const id=modelData.id; if(editor.applyList()) editor.controller.launchRoutedApp(editor.profile.name,id) }
                }
                QQC.CheckBox { Accessible.name: modelData.name; checked: editor.selected(modelData.id); enabled: editor.canEditList && (modelData.eligible || editor.selected(modelData.id)); onClicked: editor.choose(modelData.id,checked) }
            }
        }
        QQC.Button {
            text: "Clear unavailable selections"
            visible: editor.chosen.some(function(id){return !editor.installed.some(function(a){return a.id===id && a.eligible})})
            enabled: editor.canEditList
            onClicked: editor.chosen=editor.chosen.filter(function(id){return editor.installed.some(function(a){return a.id===id && a.eligible})})
        }
        QQC.Label { Layout.fillWidth: true; visible: editor.filtered.length===0; text: "No applications match."; opacity: 0.7; wrapMode: Text.Wrap }
        QQC.Label { Layout.fillWidth: true; visible: !!editor.profile&&editor.profile.active&&!editor.profile.appScopeReady; text: "Routing group is unavailable. Reconnect in the current desktop session."; color: editor.warning; wrapMode: Text.Wrap }
        QQC.Label { Layout.fillWidth: true; text: "Quit running apps first. Start selected apps here and removed apps normally. Flatpaks use their default command. System DNS is separate. Snap routing unavailable."; wrapMode: Text.Wrap; font.pixelSize: 11; opacity: 0.8 }
    }
    QQC.Label {
        visible:editor.needsDnsChoice;Layout.fillWidth:true;wrapMode:Text.Wrap;color:editor.warning
        text:"Profile DNS stays inactive in app mode. System DNS may go outside the VPN."
    }
    QQC.CheckBox {
        visible:editor.needsDnsChoice
        text:"Keep DNS for other routing modes"
        checked:editor.acceptSystemDns
        onToggled:editor.acceptSystemDns=checked
    }
    RowLayout {
        Layout.fillWidth: true
        Segment { text: "Cancel"; onClicked: editor.closeRequested() }
        Segment {
            selected: true
            text: editor.listOnly ? (editor.dirty ? "Apply apps" : "Done") : "Save routing"
            enabled: editor.listOnly ? editor.canEditList && editor.validList :
                !editor.locked && !!editor.profile && (!editor.needsDnsChoice || editor.acceptSystemDns) && (!editor.profile.routingError || editor.kind==="original") &&
                (editor.kind!=="networks" || editor.ruleText.trim().length>0) && (!editor.isApps || (editor.chosen.length>0 && editor.validList))
            onClicked: {
                if(editor.listOnly){ if(editor.applyList()) editor.closeRequested(); return }
                editor.controller.saveRouting(editor.profile.name,editor.kind==="original"?"original":editor.kind+"-"+editor.direction,editor.ruleText,editor.revision,editor.chosen,editor.needsDnsChoice && editor.acceptSystemDns)
            }
        }
    }
}
