import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Bridge tethering page: hotspot power, join QR, name and password, auto-off, connected devices.
ColumnLayout {
    id: page
    required property bool monitoring
    signal back()
    spacing: 8

    readonly property string ssid: Ui.hotspotName
    readonly property string uuid: Ui.hotspotUuid
    readonly property bool available: Ui.hotspotAvailable
    readonly property bool configured: Ui.hotspotConfigured
    readonly property bool active: Ui.hotspotActive
    readonly property string hotspotDevice: Ui.hotspotDevice
    readonly property bool busy: operation.running || action !== ""
    readonly property string status: busy ? "Working…" : !available ? "Unavailable" : active ? "On" : "Off"
    readonly property bool validPassword: /^[ -~]{8,63}$/.test(password.text) || /^[0-9A-Fa-f]{64}$/.test(password.text)
    readonly property bool canSave: available && !busy && nameField.text.length > 0
        && encodeURIComponent(nameField.text).replace(/%[0-9A-F]{2}/g, "_").length <= 32
        && (validPassword || (configured && password.text === ""))
        && (nameField.text !== ssid || password.text !== "")
    property bool editingName: false
    property string action: ""
    property string message: ""
    property var adapters: []
    property string adapterName: ""      // "" lets NetworkManager pick the adapter
    property var clients: []
    property string gateway: ""
    property string uplink: ""
    property bool stationsVerified: false
    property int emptyChecks: 0
    property bool idleOff: false
    property int idleMinutes: 10
    property bool revealed: false
    property string savedPsk: ""
    property bool showQr: false
    property int qrRevision: 0

    function toggleReveal() {
        revealed = !revealed
        savedPsk = ""
        if (revealed && !password.text && configured) readPassword.running = true
    }

    function refresh() {
        if (!page.busy) {
            Ui.refreshHotspot()
            if (page.visible && !page.active) adapterCheck.running = true
        }
    }

    function startHotspot() {
        const args = ["up", "uuid", uuid]
        if (adapterName !== "") args.push("ifname", adapterName)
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
        revealed = false
        operation.running = true
        password.text = ""
    }

    onMonitoringChanged: if (monitoring) refresh()
    onVisibleChanged: {
        if (visible) { nameField.text = ssid; refresh() }
        else {
            revealed = false
            savedPsk = ""
            showQr = false
            password.text = ""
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
                if (page.visible && page.monitoring && page.revealed && !password.text)
                    page.savedPsk = line
            }
        }
        onExited: code => {
            if (page.visible && page.revealed && !password.text && (code !== 0 || !page.savedPsk)) {
                page.revealed = false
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
                    page.adapters = names
                    if (names.indexOf(page.adapterName) < 0) page.adapterName = ""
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
            page.emptyChecks = page.idleOff && snapshot.verified && snapshot.clients.length === 0
                ? page.emptyChecks + 1 : 0
            // Count successful checks so suspend or a failed query cannot consume the idle window.
            if (page.emptyChecks > page.idleMinutes * 12) {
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
                    page.qrRevision++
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

    RowLayout {
        visible: page.available
        Layout.fillWidth: true
        spacing: 8
        Tile {
            Layout.fillWidth: true; Layout.preferredWidth: 2
            glyph: Theme.g(0xF0003); title: "Hotspot"
            sub: page.busy ? "Working…" : page.active ? page.ssid : page.configured ? "Off" : "Set a name and password first"
            on: page.active; onColor: Theme.gold
            interactive: !page.busy && (page.active || page.configured)
            onClicked: if (interactive) page.active ? page.stopHotspot() : page.startHotspot()
        }
        Tile {
            Layout.fillWidth: true; Layout.preferredWidth: 1
            glyph: Theme.g(0xF0432); title: "Join QR"; sub: page.showQr ? "Hide" : "Scan to join"
            on: page.showQr
            interactive: page.configured && !page.busy
            onClicked: if (interactive) page.showQr = !page.showQr
        }
    }

    HotspotQr { visible: page.showQr && page.configured; uuid: page.uuid; revision: page.qrRevision }

    Text {
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: !page.available ? "NetworkManager unavailable."
            : page.active ? "Sharing on " + page.hotspotDevice + " · " + (page.gateway || "IP pending")
                + "\nInternet via " + (page.uplink || "no route yet")
            : "Use LAN, USB tethering or a second Wi-Fi adapter for internet. Sharing from the only Wi-Fi adapter drops your Wi-Fi."
        font.family: Theme.font; font.pixelSize: 11
        color: Theme.subtext
        wrapMode: Text.WordWrap
        renderType: Text.NativeRendering
    }

    Repeater {
        model: page.available && !page.active && page.adapters.length > 1 ? [""].concat(page.adapters) : []
        delegate: PickRow {
            required property string modelData
            title: modelData === "" ? "Automatic adapter" : modelData
            current: page.adapterName === modelData
            onPicked: if (!page.busy) page.adapterName = modelData
        }
    }

    RowLayout {
        visible: page.available
        enabled: !page.busy
        Layout.fillWidth: true
        spacing: 8
        FieldBox {
            id: nameField
            Layout.preferredWidth: 1
            label: "Network name"
            hint: "Up to 32 bytes"
            onEdited: page.editingName = true
            onAccepted: password.input.forceActiveFocus()
        }
        FieldBox {
            id: password
            Layout.preferredWidth: 1
            label: "Password"
            hint: page.configured ? "Blank keeps current" : "8–63 characters"
            maxLength: 64
            secret: true
            revealed: page.revealed
            canReveal: !readPassword.running && (page.configured || password.text.length > 0)
            onRevealToggled: page.toggleReveal()
            onEdited: { page.savedPsk = ""; if (text === "") page.revealed = false }
            onAccepted: page.saveSettings()
        }
    }
    Text {
        visible: page.revealed && password.text === "" && page.savedPsk !== ""
        Layout.fillWidth: true
        textFormat: Text.PlainText
        text: "Current password: " + page.savedPsk
        font.family: Theme.font; font.pixelSize: 11
        color: Theme.text
        wrapMode: Text.WrapAnywhere
        renderType: Text.NativeRendering
    }
    PillButton {
        visible: page.available
        Layout.fillWidth: true
        primary: true
        enabled: page.canSave
        text: page.active ? "Save and reconnect devices" : "Save hotspot settings"
        onClicked: page.saveSettings()
    }

    SwitchRow {
        visible: page.available
        title: "Auto-off"
        sub: "After " + page.idleMinutes + " min with no devices"
        checked: page.idleOff
        enabled: page.idleOff || (page.active && page.stationsVerified)
        onToggled: { page.idleOff = !page.idleOff; page.emptyChecks = 0 }
    }
    RowLayout {
        visible: page.idleOff
        Layout.fillWidth: true
        spacing: 8
        Repeater {
            model: [5, 10, 15, 30]
            delegate: PillButton {
                required property int modelData
                Layout.fillWidth: true
                text: modelData + " min"
                primary: page.idleMinutes === modelData
                onClicked: { page.idleMinutes = modelData; page.emptyChecks = 0 }
            }
        }
    }

    HotspotClients {
        visible: page.active
        Layout.fillWidth: true
        clients: page.clients
        verified: page.stationsVerified
    }

    Text {
        Layout.fillWidth: true
        visible: text !== ""
        text: page.message
        font.family: Theme.font; font.pixelSize: 11
        color: text === "Hotspot settings saved." ? Theme.subtext : Theme.red
        wrapMode: Text.WordWrap
        renderType: Text.NativeRendering
    }
}
