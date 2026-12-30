import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC

Rectangle {
    id: root
    color: "#141820"
    implicitWidth: 405
    implicitHeight: Math.min(680, Math.max(190, mainColumn.implicitHeight+24))
    property bool keepOpen: backend.busy || formMode !== ""
    function resetPanel() { closeForm(); showSettings=false }
    function openSettings() { closeForm(); showSettings=true }
    function disconnectPrompt() { begin("all", "") }
    property string selected: ""
    property string formMode: ""
    property string formName: ""
    property string formPath: ""
    property string formText: ""
    property string formRev: ""
    property bool acknowledged: false
    property bool showSettings: false
    property color foreground: "#e4e9ef"
    property color green: "#65ebae"
    property color amber: "#e4a63d"
    property color muted: "#9ba3ae"
    function profile(name) {
        for (let i=0; i<backend.profiles.length; ++i)
            if (backend.profiles[i].name === name) return backend.profiles[i]
        return null
    }
    function begin(mode, name) {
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
        if (p.routingMode === "networks-include") return "Split · Networks in VPN"
        if (p.routingMode === "networks-bypass") return "Split · Networks bypass"
        if (p.routingMode === "apps-include") return p.appCount+" selected · via VPN"
        if (p.routingMode === "apps-bypass") return p.appCount+" selected · bypass"
        return p.routingLabel === "original-full" ? "Full tunnel" : "Configured routes"
    }
    function statusText(p) {
        if (p.blocked) return "Unsafe profile permissions"
        if (!p.active) return "Inactive"
        if (!p.managed) return "External interface · read only"
        if (p.handshakeAge < 0) return "Interface up · no handshake yet"
        if (p.handshakeAge > 180) return "Interface up · last handshake " + Math.floor(p.handshakeAge/60) + " min ago"
        return "Active · " + (p.addresses || "No assigned IP")
    }
    function statusColor(p) {
        if (p.blocked) return "#ff7777"
        if (!p.active) return root.muted
        return p.handshakeAge >= 0 && p.handshakeAge <= 180 ? root.green : root.amber
    }
    Connections {
        target: backend
        function onEditorLoaded(name, content, revision) {
            root.begin("edit", name)
            root.formText=content; root.formRev=revision
        }
        function onEditorSaved() { root.closeForm() }
    }
        QQC.ScrollView {
            id: scroll
            anchors.fill: parent; anchors.margins: 10
            clip: true
            contentWidth: availableWidth
            QQC.ScrollBar.horizontal.policy: QQC.ScrollBar.AlwaysOff
            ColumnLayout {
                id: mainColumn
                width: scroll.availableWidth
                spacing: 9
                RowLayout {
                    Layout.fillWidth: true; spacing: 10
                    Image { Layout.preferredWidth: 44; Layout.preferredHeight: 44; source: backend.logoUrl; fillMode: Image.PreserveAspectFit }
                    ColumnLayout {
                        Layout.fillWidth: true; spacing: 2
                        QQC.Label { textFormat: Text.PlainText; text: backend.updateAvailable ? "WG Tray · Update" : "WG Tray"; font.pixelSize: 19; font.bold: true }
                        RowLayout {
                            spacing: 6
                            Rectangle { width: 8; height: 8; radius: 4; color: !backend.ready ? root.amber : backend.activeCount ? root.green : root.muted }
                            QQC.Label { textFormat: Text.PlainText; text: !backend.ready ? "Status unavailable" : backend.activeCount===1 ? "1 active tunnel" : backend.activeCount + " active tunnels"; opacity: 0.8; font.pixelSize: 12 }
                        }
                    }
                    QQC.ToolButton { icon.name: "document-import"; text: "Import"; display: QQC.AbstractButton.IconOnly; enabled: !backend.busy; onClicked: root.begin("import", "") }
                    QQC.ToolButton { icon.name: "list-add"; text: "New"; display: QQC.AbstractButton.IconOnly; enabled: !backend.busy; onClicked: { root.begin("new", ""); root.formText="[Interface]\nPrivateKey = \nAddress = \n\n[Peer]\nPublicKey = \nAllowedIPs = \nEndpoint = \n" } }
                    QQC.ToolButton { icon.name: "configure"; text: "Settings"; display: QQC.AbstractButton.IconOnly; onClicked: { root.closeForm(); root.showSettings=!root.showSettings } }
                }
                Rectangle { Layout.fillWidth: true; height: 1; color: root.foreground; opacity: 0.12 }
                Rectangle {
                    id: publicIpCard
                    visible: root.formMode==="" && !root.showSettings
                    Layout.fillWidth: true; implicitHeight: publicIpColumn.implicitHeight+22; radius: 9
                    color: backend.activeCount>0 ? Qt.rgba(root.green.r,root.green.g,root.green.b,0.07) : Qt.rgba(root.foreground.r,root.foreground.g,root.foreground.b,0.035)
                    border.width: 1
                    border.color: backend.activeCount>0 ? root.green : Qt.rgba(root.foreground.r,root.foreground.g,root.foreground.b,0.18)
                    ColumnLayout {
                        id: publicIpColumn; anchors.fill: parent; anchors.margins: 11; spacing: 6
                        RowLayout {
                            Layout.fillWidth: true; spacing: 9
                            QQC.Label { textFormat: Text.PlainText; text: backend.location.flag; font.pixelSize: 32; font.family: "Noto Color Emoji"; opacity: backend.location.stale ? 0.65 : 1 }
                            ColumnLayout {
                                Layout.fillWidth: true; spacing: 2
                                QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; text: backend.location.country || "Public IP & location"; font.bold: true; font.pixelSize: 17; elide: Text.ElideRight }
                                QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; text: backend.location.ip || "—"; font.pixelSize: 13; wrapMode: Text.WrapAnywhere; opacity: backend.location.stale ? 0.65 : 1 }
                            }
                            QQC.ToolButton { icon.name: "edit-copy"; text: "Copy public IP"; display: QQC.AbstractButton.IconOnly; enabled: backend.location.ip.length>0 && !backend.location.stale; onClicked: backend.location.copyIp() }
                            QQC.ToolButton { icon.name: "view-refresh"; text: "Refresh public IP"; display: QQC.AbstractButton.IconOnly; enabled: backend.location.canRefresh; onClicked: backend.location.refresh() }
                        }
                        Rectangle { Layout.fillWidth: true; height: 1; color: root.foreground; opacity: 0.12 }
                        RowLayout {
                            Layout.fillWidth: true; spacing: 6
                            Rectangle { Layout.preferredWidth: 7; Layout.preferredHeight: 7; radius: 4; color: !backend.ready ? root.amber : backend.activeCount>0 ? root.green : root.muted }
                            QQC.Label { textFormat: Text.PlainText; text: !backend.ready ? "VPN status unknown" : backend.activeCount>0 ? "VPN active" : "VPN inactive"; color: backend.ready && backend.activeCount>0 ? root.green : root.foreground; font.pixelSize: 11 }
                            QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; horizontalAlignment: Text.AlignRight; text: backend.location.status; font.pixelSize: 11; opacity: 0.78; wrapMode: Text.Wrap }
                        }
                        QQC.Label { Layout.fillWidth: true; visible: root.hasActiveAppRouting(); text: "Public IP of WG Tray, not individual applications"; opacity: 0.75; font.pixelSize: 10; wrapMode: Text.Wrap }
                        QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; visible: backend.location.stale && backend.location.ip.length>0; text: "Last known IP · " + backend.location.updated; font.pixelSize: 10; color: root.amber; wrapMode: Text.Wrap }
                    }
                }
                QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; visible: backend.error.length>0; color: "#ff7777"; text: backend.error; wrapMode: Text.Wrap }
                QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; visible: backend.notice.length>0; color: root.green; text: backend.notice; wrapMode: Text.Wrap }
                QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; visible: root.formMode==="" && !root.showSettings && backend.ready && backend.profiles.length===0; text: "No profiles in /etc/wireguard. Import or create one."; wrapMode: Text.Wrap }
                Repeater {
                    model: root.formMode==="" && !root.showSettings ? backend.profiles : []
                    delegate: Rectangle {
                        id: rowCard
                        required property var modelData
                        property var p: modelData
                        Layout.fillWidth: true; implicitHeight: 67; radius: 9
                        color: p.active ? Qt.rgba(root.green.r,root.green.g,root.green.b,0.10) : Qt.rgba(root.foreground.r,root.foreground.g,root.foreground.b,0.035)
                        border.width: 1; border.color: p.active ? root.statusColor(p) : Qt.rgba(root.foreground.r,root.foreground.g,root.foreground.b,0.17)
                        RowLayout {
                            anchors.fill: parent; anchors.margins: 10; spacing: 9
                            Rectangle { Layout.preferredWidth: 10; Layout.preferredHeight: 10; radius: 5; color: root.statusColor(rowCard.p) }
                            Item {
                                Layout.fillWidth: true; Layout.fillHeight: true
                                Column {
                                    anchors.verticalCenter: parent.verticalCenter; width: parent.width; spacing: 3
                                    QQC.Label { textFormat: Text.PlainText; text: rowCard.p.name; width: parent.width; elide: Text.ElideRight; font.bold: true; font.pixelSize: 15 }
                                    QQC.Label { textFormat: Text.PlainText;
                                        width: parent.width; elide: Text.ElideRight; font.pixelSize: 11; opacity: 0.8
                                        text: rowCard.p.active && rowCard.p.handshakeAge>=0 && rowCard.p.handshakeAge<=180 && root.selected!==rowCard.p.name ? "↑ " + backend.formatBytes(rowCard.p.txRate) + "/s  ↓ " + backend.formatBytes(rowCard.p.rxRate) + "/s" : root.statusText(rowCard.p)
                                    }
                                    QQC.Label { width: parent.width; text: root.routingText(rowCard.p); font.pixelSize: 10; opacity: 0.8; elide: Text.ElideRight }
                                }
                                MouseArea { anchors.fill: parent; onClicked: { root.closeForm(); root.showSettings=false; root.selected=root.selected===rowCard.p.name?"":rowCard.p.name } }
                            }
                            QQC.ToolButton { icon.name: "configure"; text: "Routing"; display: QQC.AbstractButton.IconOnly; enabled: rowCard.p.managed && !rowCard.p.blocked && !backend.busy; onClicked: root.begin("routing",rowCard.p.name) }
                            QQC.Switch {
                                checked: rowCard.p.active
                                enabled: backend.ready && !backend.busy && rowCard.p.managed && !rowCard.p.blocked
                                onToggled: {
                                    let desired=checked
                                    checked=Qt.binding(function(){ return rowCard.p.active })
                                    if (desired && rowCard.p.conflicts) root.begin("conflict", rowCard.p.name)
                                    else backend.toggle(rowCard.p.name,desired)
                                }
                            }
                            QQC.ToolButton { icon.name: root.selected===rowCard.p.name ? "go-up" : "go-down"; text: "Details"; display: QQC.AbstractButton.IconOnly; onClicked: { root.closeForm(); root.selected=root.selected===rowCard.p.name?"":rowCard.p.name; root.showSettings=false } }
                        }
                    }
                }
                Rectangle {
                    id: details
                    property var p: root.profile(root.selected)
                    visible: p!==null && root.formMode==="" && !root.showSettings
                    Layout.fillWidth: true; implicitHeight: visible?detailsColumn.implicitHeight+22:0; radius: 9
                    color: Qt.rgba(root.foreground.r,root.foreground.g,root.foreground.b,0.035)
                    border.color: Qt.rgba(root.foreground.r,root.foreground.g,root.foreground.b,0.18)
                    ColumnLayout {
                        id: detailsColumn; anchors.fill: parent; anchors.margins: 11; spacing: 8
                        RowLayout {
                            Layout.fillWidth: true
                            QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; text: details.p?details.p.name:""; font.bold: true; elide: Text.ElideRight }
                            QQC.ToolButton { icon.name: "document-edit"; text: "Edit"; display: QQC.AbstractButton.IconOnly; enabled: details.p && details.p.managed && !details.p.active && !details.p.blocked && details.p.routingMode === "original" && !backend.busy; onClicked: backend.edit(root.selected) }
                            QQC.ToolButton { icon.name: "document-export"; text: "Export"; display: QQC.AbstractButton.IconOnly; enabled: details.p && details.p.managed && !details.p.blocked && !backend.busy; onClicked: root.begin("export",root.selected) }
                            QQC.ToolButton { icon.name: "edit-delete"; text: "Delete"; display: QQC.AbstractButton.IconOnly; enabled: details.p && details.p.managed && !details.p.active && !details.p.autostart && !details.p.blocked && !backend.busy; onClicked: root.begin("delete",root.selected) }
                        }
                        Repeater {
                            model: details.p ? [
                                ["Tunnel IP",details.p.addresses || "—"],
                                ["Latest handshake",details.p.handshakeAge<0?"None":backend.formatDuration(details.p.handshakeAge)+" ago"],
                                ["Peers",details.p.handshaken+" / "+details.p.peers+" ever handshaken"],
                                ["Download",backend.formatBytes(details.p.rxRate)+"/s · "+backend.formatBytes(Number(details.p.rx))],
                                ["Upload",backend.formatBytes(details.p.txRate)+"/s · "+backend.formatBytes(Number(details.p.tx))],
                                ["Observed uptime",details.p.active?backend.formatDuration(details.p.uptime):"—"],
                                ["Endpoint",details.p.endpoints||"—"], ["Allowed IPs",details.p.routes||"—"]
                            ] : []
                            delegate: RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                QQC.Label { textFormat: Text.PlainText; Layout.preferredWidth: 118; text: modelData[0]; opacity: 0.78; font.pixelSize: 12 }
                                QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; text: modelData[1]; wrapMode: Text.WrapAnywhere; horizontalAlignment: Text.AlignRight; font.pixelSize: 12 }
                            }
                        }
                        QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; visible: details.p && !!details.p.conflicts; text: details.p?"Possible routing conflict: "+details.p.conflicts:""; color: root.amber; wrapMode: Text.Wrap }
                        QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; visible: details.p && details.p.hooks; text: "Contains root-executed wg-quick hooks"; color: root.amber; wrapMode: Text.Wrap }
                        QQC.Label { Layout.fillWidth: true; visible: details.p && details.p.legacyRouting; text: "Legacy split routing: disconnect and resave Routing to enable multiple network profiles."; color: root.amber; wrapMode: Text.Wrap }
                        RowLayout {
                            Layout.fillWidth: true
                            QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; text: details.p && details.p.routingMode.indexOf("apps-")===0 ? "Connect at login" : "Connect on boot" }
                            QQC.Switch { checked: details.p?details.p.autostart:false; enabled: details.p && details.p.managed && details.p.autostartSupported && !details.p.blocked && !backend.busy; onToggled: { let desired=checked; checked=Qt.binding(function(){ return details.p ? details.p.autostart : false }); if(desired && details.p.startupConflicts) root.begin("startupconflict",root.selected); else backend.autostart(root.selected,desired) } }
                        }
                    }
                }
                Loader {
                    Layout.fillWidth: true; active: root.formMode==="routing" && root.profile(root.formName)!==null
                    visible: active
                    sourceComponent: RoutingEditor {
                        controller: backend
                        profile: root.profile(root.formName)
                        accent: root.green
                        warning: root.amber
                        onCloseRequested: root.closeForm()
                    }
                }
                ColumnLayout {
                    Layout.fillWidth: true; visible: root.formMode!=="" && root.formMode!=="routing"; spacing: 7
                    QQC.Label { textFormat: Text.PlainText; text: ({"new":"Create profile","edit":"Edit profile","import":"Import configuration","export":"Export configuration","delete":"Delete profile","all":"Disconnect managed tunnels","conflict":"Possible routing conflict","startupconflict":"Startup routing conflict"})[root.formMode]||""; font.bold: true; font.pixelSize: 16 }
                    QQC.TextField { Layout.fillWidth: true; visible: root.formMode==="new"||root.formMode==="import"; placeholderText: "Interface name (1–15 characters)"; text: root.formName; onTextEdited: root.formName=text }
                    QQC.TextField { Layout.fillWidth: true; visible: root.formMode==="import"||root.formMode==="export"; placeholderText: "/home/user/Downloads/profile.conf"; text: root.formPath; onTextEdited: root.formPath=text }
                    QQC.TextArea { Layout.fillWidth: true; Layout.preferredHeight: 205; visible: root.formMode==="new"||root.formMode==="edit"; text: root.formText; onTextChanged: if(visible) root.formText=text; font.family: "monospace"; font.pixelSize: 12; wrapMode: TextEdit.Wrap; selectByMouse: true; placeholderText: "WireGuard configuration" }
                    QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; visible: root.formMode==="delete"||root.formMode==="all"||root.formMode==="conflict"||root.formMode==="startupconflict"||root.formMode==="export"; wrapMode: Text.Wrap; text: root.formMode==="delete"?"Permanently remove "+root.formName+".conf?":root.formMode==="all"?"Disconnect all managed active tunnels? External interfaces are not modified.":root.formMode==="conflict"?"Routes or routing resources may conflict with another active tunnel. Continue only if intentional.":root.formMode==="startupconflict"?"One or more startup profiles may conflict. Enable anyway only if intentional.":"Export contains private keys. Existing files are never overwritten." }
                    QQC.CheckBox { Layout.fillWidth: true; visible: root.formMode==="new"||root.formMode==="edit"||root.formMode==="import"; text: "I trust this config and any root hooks"; checked: root.acknowledged; onToggled: root.acknowledged=checked }
                    RowLayout {
                        Layout.fillWidth: true
                        QQC.Button { text: "Cancel"; onClicked: root.closeForm() }
                        Item { Layout.fillWidth: true }
                        QQC.Button {
                            text: ({"new":"Create","edit":"Save","import":"Import","export":"Export","delete":"Delete","all":"Disconnect","conflict":"Connect anyway","startupconflict":"Enable anyway"})[root.formMode]||"Apply"
                            enabled: !backend.busy && (!(root.formMode==="new"||root.formMode==="edit"||root.formMode==="import")||root.acknowledged)
                            onClicked: {
                                let m=root.formMode, n=root.formName, path=root.formPath
                                if (m==="new") backend.create(n,root.formText)
                                else if (m==="edit") backend.save(n,root.formText,root.formRev)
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
                    Layout.fillWidth: true; visible: root.showSettings && root.formMode===""
                    QQC.Label { textFormat: Text.PlainText; text: "Settings"; font.bold: true }
                    RowLayout {
                        Layout.fillWidth: true
                        QQC.Label { text: "WG Tray 0.4.5"; Layout.fillWidth: true }
                        QQC.Button { text: "Check updates"; enabled: !backend.checkingUpdates; onClicked: backend.checkUpdates(false) }
                        QQC.Button { text: "Download"; visible: backend.updateAvailable; enabled: !backend.checkingUpdates; onClicked: backend.checkUpdates(true) }
                    }
                    QQC.Label { Layout.fillWidth: true; textFormat: Text.PlainText; text: backend.updateMessage; visible: text.length>0; wrapMode: Text.WrapAnywhere; font.pixelSize: 12 }
                    QQC.CheckBox { text: "Check for updates daily on open"; checked: backend.autoUpdates; onToggled: backend.autoUpdates=checked }

                    RowLayout { Layout.fillWidth: true; QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; text: "Public IP and country" } QQC.Switch { checked: backend.location.enabled; onToggled: backend.location.enabled=checked } }
                    QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; text: "Public IP lookup uses ip-api.com over HTTP. The provider sees your egress IP; location is approximate and does not prove VPN protection. Refreshes on tunnel changes and every 60 s while open."; wrapMode: Text.Wrap; opacity: 0.8; font.pixelSize: 11 }
                    RowLayout { Layout.fillWidth: true; QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; text: "Refresh while popup is open (s)" } QQC.SpinBox { from: 2; to: 30; value: backend.refreshSeconds; onValueModified: backend.refreshSeconds=value } }
                    QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; text: "No periodic refresh with popup closed. Profiles: /etc/wireguard. Independent frontend; not affiliated with WireGuard."; wrapMode: Text.Wrap; opacity: 0.8; font.pixelSize: 11 }
                    QQC.Button { text: "Disconnect managed tunnels…"; enabled: backend.activeCount>0 && !backend.busy; onClicked: root.begin("all","") }
                }
                RowLayout {
                    Layout.fillWidth: true
                    QQC.Label { textFormat: Text.PlainText; Layout.fillWidth: true; text: backend.busy?"Working…":"wg-quick · v0.4.5"; opacity: 0.6; font.pixelSize: 11 }
                }
            }
        }
}
