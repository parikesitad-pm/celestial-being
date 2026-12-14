import QtQuick
import QtCore
import QtQuick.Layouts

// Devices on the hotspot. Names the pilot gives them are kept per MAC address.
ColumnLayout {
    id: list
    required property var clients
    required property bool verified
    property string editMac: ""
    property int namesRevision: 0
    spacing: 6

    Settings {
        id: deviceNames
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/dap-shell/tethering-client-names.ini"
    }
    function label(client) {
        list.namesRevision
        return deviceNames.value(client.mac, "") || client.name || "Unknown device"
    }
    function startRename(client) {
        editMac = client.mac
        nameBox.text = deviceNames.value(client.mac, "") || client.name || ""
        nameBox.input.forceActiveFocus()
        nameBox.input.selectAll()
    }
    function rememberName() {
        if (!editMac) return
        deviceNames.setValue(editMac, nameBox.text.trim())
        deviceNames.sync()
        namesRevision++
        editMac = ""
    }
    onVisibleChanged: if (!visible) editMac = ""

    Text {
        Layout.fillWidth: true
        text: list.verified ? "Devices · " + list.clients.length
            : "Devices · " + list.clients.length + " detected · auto-off paused"
        font.family: Theme.font; font.pixelSize: 11; font.weight: Font.DemiBold
        color: Theme.subtext
        renderType: Text.NativeRendering
    }
    Text {
        visible: list.clients.length === 0
        Layout.fillWidth: true
        text: "No devices yet. Show the join QR to connect a phone."
        font.family: Theme.font; font.pixelSize: 12
        color: Theme.subtext
        wrapMode: Text.WordWrap
        renderType: Text.NativeRendering
    }
    Repeater {
        model: list.clients
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property string name: list.label(modelData)
            Layout.fillWidth: true
            implicitHeight: 48
            radius: 14
            color: list.editMac === modelData.mac ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22) : Theme.tile
            RowLayout {
                anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 8
                spacing: 8
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Text { Layout.fillWidth: true; textFormat: Text.PlainText; text: row.name; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.text; elide: Text.ElideRight; renderType: Text.NativeRendering }
                    Text { Layout.fillWidth: true; text: (row.modelData.ip || "IP pending") + " · " + row.modelData.mac; font.family: Theme.font; font.pixelSize: 11; font.features: { "tnum": 1 }; color: Theme.subtext; elide: Text.ElideRight; renderType: Text.NativeRendering }
                }
                Rectangle {
                    Layout.preferredWidth: 32; Layout.preferredHeight: 32; radius: 16
                    color: ren.containsMouse ? Theme.tileHover : "transparent"
                    Accessible.role: Accessible.Button
                    Accessible.name: "Rename " + row.name
                    Text { anchors.centerIn: parent; text: Theme.g(0xF03EB); font.family: Theme.iconFont; font.pixelSize: 15; color: Theme.subtext; renderType: Text.NativeRendering }
                    MouseArea { id: ren; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: list.startRename(row.modelData) }
                }
            }
        }
    }
    RowLayout {
        visible: list.editMac !== ""
        Layout.fillWidth: true
        spacing: 8
        FieldBox {
            id: nameBox
            label: "Name for " + list.editMac
            hint: "Device name"
            maxLength: 64
            onAccepted: list.rememberName()
            onEscaped: list.editMac = ""
        }
        PillButton { Layout.alignment: Qt.AlignBottom; Layout.bottomMargin: 4; text: "Save"; primary: true; onClicked: list.rememberName() }
        PillButton { Layout.alignment: Qt.AlignBottom; Layout.bottomMargin: 4; text: "Cancel"; onClicked: list.editMac = "" }
    }
}
