import QtQuick
import QtQuick.Layouts
import org.kde.kirigami as Kirigami
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import Local.WgTray 1.0

PlasmoidItem {
    id: tray
    Plasmoid.status: PlasmaCore.Types.ActiveStatus
    Plasmoid.icon: "dev.vaggos.wgtray"
    toolTipMainText: "WG Tray"
    toolTipSubText: !bridge.ready ? "Status unavailable" : bridge.activeCount+" active tunnel(s)"
    hideOnWindowDeactivate: !bridge.busy && (!panelRef || !panelRef.keepOpen)
    property var panelRef: null
    property string pendingPage: ""
    Backend { id: bridge; opened: tray.expanded }
    function openPage(page) {
        pendingPage=page
        expanded=true
        Qt.callLater(applyPage)
    }
    function applyPage() {
        if (!panelRef || !pendingPage) return
        if(pendingPage==="all")panelRef.disconnectPrompt()
        else panelRef.openSettings()
        pendingPage=""
    }
    onExpandedChanged: if (!expanded && panelRef)panelRef.resetPanel()
    Plasmoid.contextualActions: [
        PlasmaCore.Action { text:"Refresh";icon.name:"view-refresh";onTriggered:bridge.refresh() },
        PlasmaCore.Action { text:"Disconnect managed tunnels…";icon.name:"network-disconnect";enabled:bridge.ready && bridge.activeCount>0;onTriggered:tray.openPage("all") },
        PlasmaCore.Action { text:"Settings";icon.name:"configure";onTriggered:tray.openPage("settings") }
    ]
    compactRepresentation: Item {
        implicitWidth: Kirigami.Units.iconSizes.medium
        implicitHeight: Kirigami.Units.iconSizes.medium
        Image { anchors.centerIn: parent; width: Math.min(parent.width,parent.height); height: width; source: bridge.logoUrl; fillMode: Image.PreserveAspectFit; smooth: true }
        MouseArea { anchors.fill: parent; onClicked: tray.expanded=!tray.expanded }
    }
    fullRepresentation: Panel {
        backend: bridge
        Layout.minimumWidth: 350
        Layout.preferredWidth: 380
        Layout.minimumHeight: 180
        Layout.preferredHeight: implicitHeight
        id: bodyPanel
        Component.onCompleted: { tray.panelRef=bodyPanel; Qt.callLater(tray.applyPage) }
    }
}
