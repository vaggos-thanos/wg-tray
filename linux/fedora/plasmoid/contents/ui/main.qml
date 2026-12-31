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
    toolTipSubText: bridge.updateAvailable?"Update available · "+bridge.nextVersion:!bridge.ready ? "Status unavailable" : bridge.activeCount+" active tunnel(s)"
    hideOnWindowDeactivate: !bridge.busy && (!panelRef || !panelRef.keepOpen)
    property var panelRef: null
    property string pendingPage: ""
    Backend { id: bridge; opened: tray.expanded || !!(tray.panelRef && tray.panelRef.detailShown) }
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
        Rectangle {
            visible:bridge.updateAvailable
            width:Math.max(9,Math.ceil(Math.min(parent.width,parent.height)*0.54));height:width;radius:width/2
            anchors.right:parent.right;anchors.bottom:parent.bottom
            color:"#ffce48";border.color:"#191b22";border.width:1
            Text { anchors.centerIn:parent;text:"!";color:"#201702";font.pixelSize:Math.max(8,Math.round(parent.width*0.83));font.bold:true }
        }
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
