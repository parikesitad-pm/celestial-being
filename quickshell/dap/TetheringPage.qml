import QtQuick
import QtCore
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

ColumnLayout {
    id: page
    required property bool monitoring
    signal back()

    readonly property string ssid: Ui.hotspotName
    property bool editingName: false
    readonly property bool canSave: available && !busy && nameField.text.length > 0
        && encodeURIComponent(nameField.text).replace(/%[0-9A-F]{2}/g, "_").length <= 32
        && (validPassword || (configured && password.text === ""))
        && (nameField.text !== ssid || password.text !== "")
    readonly property string uuid: Ui.hotspotUuid
    readonly property bool busy: operation.running || action !== ""
    readonly property string status: busy ? "Working…" : !available ? "Unavailable" : active ? "On" : "Off"
    readonly property bool validPassword: /^[ -~]{8,63}$/.test(password.text) || /^[0-9A-Fa-f]{64}$/.test(password.text)
    readonly property bool available: Ui.hotspotAvailable
    readonly property bool configured: Ui.hotspotConfigured
    readonly property bool active: Ui.hotspotActive
    property string action: ""
    property string message: ""
    readonly property string hotspotDevice: Ui.hotspotDevice
    property var adapters: []
    property var clients: []
    property string gateway: ""
    property string uplink: ""
    property bool stationsVerified: false
    property int emptyChecks: 0
    property string editMac: ""
    property int namesRevision: 0
    Settings {
        id: deviceNames
        location: StandardPaths.writableLocation(StandardPaths.GenericConfigLocation) + "/dap-shell/tethering-client-names.ini"
    }
    function rememberName() {
        if (!editMac) return
        deviceNames.setValue(editMac, clientName.text.trim())
        deviceNames.sync()
        namesRevision++
        editMac = ""
    }

    function refresh() {
        if (!page.busy) {
            Ui.refreshHotspot()
            if (page.visible && !page.active) adapterCheck.running = true
        }
    }

    function startHotspot() {
        const args = ["up", "uuid", uuid]
        if (adapter.currentIndex > 0) args.push("ifname", adapter.currentText)
        runOperation("start", args)
    }

    function stopHotspot() {
        runOperation("stop", ["down", "uuid", uuid])
    }

    onHotspotDeviceChanged: {
        clients = []
        uplink = ""
        gateway = ""
        stationsVerified = false
        emptyChecks = 0
        if (hotspotDevice !== "" && !clientCheck.running) clientCheck.running = true
    }

    function runOperation(nextAction, args) {
        message = ""
        action = nextAction
        operation.command = ["nmcli", "--wait", "20", "connection"].concat(args)
        operation.running = true
    }

    function saveSettings() {
        if (!canSave) return
        message = ""
        action = "save"
        operation.command = ["python", Quickshell.shellDir + "/tethering-password.py", configured ? "update" : "create", nameField.text, uuid]
        operation.resumeDevice = active ? hotspotDevice : ""
        operation.secret = password.text
        reveal.checked = false
        operation.running = true
        password.clear()
    }

    onMonitoringChanged: if (monitoring) refresh()
    onVisibleChanged: {
        if (visible) { nameField.text = ssid; refresh() }
        else {
            reveal.checked = false
            password.clear()
            editMac = ""
            editingName = false
            nameField.text = ssid
            message = ""
        }
    }

    Connections {
        target: Ui
        function onHotspotNameChanged() {
            if (!page.editingName) nameField.text = Ui.hotspotName
        }
    }

    Process {
        id: readPassword
        command: ["nmcli", "--show-secrets", "--escape", "no", "-g",
            "802-11-wireless-security.psk", "connection", "show", "uuid", page.uuid]
        stdout: SplitParser {
            onRead: line => {
                if (page.visible && page.monitoring && reveal.checked && !password.text)
                    savedValue.text = line
            }
        }
        onExited: code => {
            if (page.visible && reveal.checked && !password.text && (code !== 0 || !savedValue.text)) {
                reveal.checked = false
                page.message = "NetworkManager could not read the saved password."
            }
        }
    }

    Process {
        id: adapterCheck
        command: ["nmcli", "-t", "-f", "DEVICE,TYPE", "device", "status"]
        stdout: StdioCollector { id: devices }
        onExited: code => {
            if (code === 0) {
                const names = devices.text.split("\n").filter(line => line.endsWith(":wifi"))
                    .map(line => line.slice(0, -5)).sort()
                if (names.join("\n") !== page.adapters.join("\n")) {
                    const selected = adapter.currentText
                    page.adapters = names
                    adapter.currentIndex = names.indexOf(selected) + 1
                }
            }
        }
    }

    Timer {
        interval: 2000
        repeat: true
        running: page.monitoring && page.visible && !page.active
        onTriggered: adapterCheck.running = true
    }

    Process {
        id: clientCheck
        property string sampledDevice: ""
        command: ["python", Quickshell.shellDir + "/tethering-clients.py", page.hotspotDevice]
        onStarted: sampledDevice = page.hotspotDevice
        stdout: StdioCollector { id: result }
        onExited: code => {
            if (sampledDevice !== page.hotspotDevice || page.hotspotDevice === "" || page.busy) return
            if (code !== 0) {
                page.clients = []
                page.uplink = ""
                page.gateway = ""
                page.stationsVerified = false
                page.emptyChecks = 0
                return
            }
            const snapshot = JSON.parse(result.text)
            page.clients = snapshot.clients
            page.gateway = snapshot.gateway
            page.uplink = snapshot.uplink || ""
            page.stationsVerified = snapshot.verified
            page.emptyChecks = idleOff.checked && snapshot.verified && snapshot.clients.length === 0
                ? page.emptyChecks + 1 : 0
            // Count successful checks so suspend or a failed query cannot consume the idle window.
            if (page.emptyChecks > idleMinutes.value * 12) {
                page.emptyChecks = 0
                page.stopHotspot()
            }
        }
    }

    Timer {
        interval: 5000
        repeat: true
        running: page.hotspotDevice !== ""
        onTriggered: if (!page.busy) clientCheck.running = true
    }

    Process {
        id: operation
        property string secret: ""
        property string resumeDevice: ""
        stdinEnabled: page.action === "save"
        onStarted: {
            if (page.action === "save") {
                write(secret + "\n")
                secret = ""
            }
        }
        onExited: code => {
            secret = ""
            const finished = page.action
            page.action = ""
            command = []
            if (code === 0) {
                if (finished === "save") {
                    page.editingName = false
                    if (resumeDevice !== "") {
                        page.runOperation("restart", ["up", "uuid", page.uuid, "ifname", resumeDevice])
                        return
                    }
                }
                page.message = finished === "save" ? "Hotspot settings saved." : ""
            } else {
                page.message = finished === "save" ? "Could not save the hotspot settings."
                    : finished === "restart" ? "Settings saved. Turn the hotspot off and on to apply them."
                    : finished === "start" ? "Could not start the hotspot. Check Wi-Fi and dnsmasq."
                    : "Could not stop the hotspot."
            }
            Ui.refreshHotspot()
        }
    }

    PageHeader { title: "Tethering"; busy: page.busy; onBack: page.back() }

    Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: !page.available ? "NetworkManager unavailable."
            : page.active ? page.ssid + " · WPA2 Personal\nHotspot: " + page.hotspotDevice + " · IPv4: " + (page.gateway || "pending")
                + "\nInternet route: " + (page.uplink || "unavailable")
            : "Use LAN, USB tethering, or a second Wi-Fi adapter for internet. Using the same adapter can disconnect Wi-Fi."
        color: Theme.subtext
        font.family: Theme.font
        font.pixelSize: 12
        wrapMode: Text.WordWrap
    }

    ComboBox {
        id: adapter
        visible: page.available && !page.active && page.adapters.length > 0
        enabled: !page.busy
        Layout.fillWidth: true
        Accessible.name: "Hotspot Wi-Fi adapter"
        model: ["Automatic adapter"].concat(page.adapters)
    }

    RowLayout {
        visible: page.available
        Layout.fillWidth: true
        spacing: 8
        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.alignment: Qt.AlignTop
            Text { text: "SSID"; font.family: Theme.font; color: Theme.subtext }
            TextField {
                id: nameField
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                visible: page.available
                enabled: !page.busy
                placeholderText: "Network name (SSID, up to 32 bytes)"
                Accessible.name: "Network name (SSID)"
                selectByMouse: true
                leftPadding: 14
                color: Theme.text
                placeholderTextColor: Theme.subtext
                font.family: Theme.font
                background: Rectangle {
                    radius: 14
                    color: Theme.tile
                    border.color: nameField.activeFocus ? Theme.accent : Theme.stroke
                }
                onTextEdited: page.editingName = true
                onAccepted: password.forceActiveFocus()
            }
        }
        ColumnLayout {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            Layout.alignment: Qt.AlignTop
            Text { text: "Password"; font.family: Theme.font; color: Theme.subtext }
            TextField {
                id: password
                Layout.fillWidth: true
                Layout.preferredHeight: 44
                visible: page.available
                enabled: !page.busy
                placeholderText: page.configured ? "New password (blank keeps current)" : "Password (8–63 characters or 64 hex digits)"
                Accessible.name: "Hotspot password"
                echoMode: reveal.checked ? TextInput.Normal : TextInput.Password
                onTextEdited: {
                    savedValue.text = ""
                    if (text === "") reveal.checked = false
                }
                maximumLength: 64
                selectByMouse: true
                leftPadding: 14
                color: Theme.text
                placeholderTextColor: Theme.subtext
                font.family: Theme.font
                background: Rectangle {
                    radius: 14
                    color: Theme.tile
                    border.color: password.activeFocus ? Theme.accent : Theme.stroke
                }
                onAccepted: page.saveSettings()
            }
            CheckBox {
                id: reveal
                visible: page.available
                enabled: !page.busy && !readPassword.running && (page.configured || password.text.length > 0)
                text: checked ? "Hide password" : "Show password"
                Accessible.name: text
                onCheckedChanged: {
                    savedValue.text = ""
                    if (checked && !password.text && page.configured) readPassword.running = true
                }
            }
            Text {
                id: savedValue
                visible: reveal.checked && !password.text && text.length > 0
                Layout.fillWidth: true
                textFormat: Text.PlainText
                wrapMode: Text.WrapAnywhere
                font.family: Theme.font
                color: Theme.text
            }
        }
    }

    Button {
        visible: password.visible
        enabled: page.canSave
        Layout.fillWidth: true
        text: page.active ? "Save and reconnect devices" : "Save hotspot settings"
        onClicked: page.saveSettings()
    }

    Button {
        visible: page.available
        enabled: !page.busy && (page.active || page.configured)
        Layout.fillWidth: true
        id: powerButton
        text: page.active ? "Turn hotspot off" : "Turn hotspot on"
        contentItem: Text {
            text: powerButton.text
            font.family: Theme.font
            color: page.active ? "#171318" : Theme.text
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
        background: Rectangle {
            implicitHeight: 40
            radius: 14
            color: page.active ? Theme.gold : Theme.tile
            border.color: powerButton.activeFocus ? Theme.accent : Theme.stroke
        }
        onClicked: page.active ? page.stopHotspot() : page.startHotspot()
    }

    CheckBox {
        id: idleOff
        Layout.fillWidth: true
        text: "Turn off when no devices are connected"
        enabled: checked || (page.active && page.stationsVerified)
        onToggled: page.emptyChecks = 0
    }

    Text {
        visible: page.active
        Layout.fillWidth: true
        text: page.stationsVerified ? page.clients.length + " connected"
            : "Auto-off paused. Showing detected devices (" + page.clients.length + ")."
        color: Theme.subtext
        font.family: Theme.font
        font.pixelSize: 12
        wrapMode: Text.WordWrap
    }

    RowLayout {
        visible: idleOff.checked
        Text { text: "Idle timeout (minutes)"; color: Theme.subtext; font.family: Theme.font }
        SpinBox {
            id: idleMinutes
            Accessible.name: "Idle timeout in minutes"
            from: 1
            to: 60
            value: 10
            editable: true
            onValueModified: page.emptyChecks = 0
        }
    }

    ListView {
        visible: page.active && count > 0
        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(count, 4) * 38
        clip: true
        model: page.clients
        delegate: RowLayout {
            id: client
            required property var modelData
            width: ListView.view.width
            height: 38
            readonly property string label: {
                const revision = page.namesRevision
                return deviceNames.value(modelData.mac, "") || modelData.name || "Unknown device"
            }
            Text {
                Layout.fillWidth: true
                textFormat: Text.PlainText
                text: client.label + "\n" + (client.modelData.ip || "IP pending") + " · " + client.modelData.mac
                elide: Text.ElideRight
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: 12
            }
            Button {
                text: "Rename"
                Accessible.name: "Rename " + client.label
                onClicked: {
                    page.editMac = client.modelData.mac
                    clientName.text = deviceNames.value(page.editMac, "") || client.modelData.name || ""
                    clientName.forceActiveFocus()
                    clientName.selectAll()
                }
            }
        }
    }

    RowLayout {
        visible: page.active && page.editMac !== ""
        Layout.fillWidth: true
        TextField {
            id: clientName
            Layout.fillWidth: true
            placeholderText: "Device name"
            Accessible.name: "Device name for " + page.editMac
            maximumLength: 64
            onAccepted: page.rememberName()
            Keys.onEscapePressed: page.editMac = ""
        }
        Button { text: "Save"; onClicked: page.rememberName() }
        Button { text: "Cancel"; onClicked: page.editMac = "" }
    }

    Text {
        Layout.fillWidth: true
        visible: text !== ""
        text: page.message
        color: text === "Hotspot settings saved." ? Theme.subtext : Theme.red
        font.family: Theme.font
        font.pixelSize: 12
        wrapMode: Text.WordWrap
    }
}
