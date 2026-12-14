import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

// Wi-Fi join code for the hotspot: a phone camera scans it and joins without typing.
Rectangle {
    id: qr
    required property string uuid
    property int revision: 0
    property var rows: []
    property string ssid: ""
    property string error: ""

    Layout.fillWidth: true
    implicitHeight: col.implicitHeight + 24
    radius: 18
    color: Theme.tile

    function load() {
        rows = []
        error = ""
        if (visible && uuid !== "" && !gen.running) gen.running = true
    }
    onVisibleChanged: {
        if (visible) load()
        else { rows = []; ssid = ""; error = "" }
    }
    onRevisionChanged: if (visible) load()

    Process {
        id: gen
        command: ["python", Quickshell.shellDir + "/tethering-qr.py", qr.uuid]
        stdout: StdioCollector { id: out }
        onExited: code => {
            if (!qr.visible) return
            if (code === 0) {
                const data = JSON.parse(out.text)
                qr.rows = data.rows
                qr.ssid = data.ssid
            } else {
                qr.error = code === 3 ? "qrencode is not installed. Install it with: sudo pacman -S qrencode"
                    : "Could not read the hotspot settings from NetworkManager."
            }
        }
    }

    ColumnLayout {
        id: col
        anchors.left: parent.left; anchors.right: parent.right; anchors.top: parent.top
        anchors.margins: 12
        spacing: 8

        // A QR code needs dark modules on a light field to scan, in both themes.
        Rectangle {
            visible: qr.error === ""
            Layout.alignment: Qt.AlignHCenter
            Layout.preferredWidth: 196; Layout.preferredHeight: 196
            radius: 12
            color: "#ffffff"
            Accessible.role: Accessible.Graphic
            Accessible.name: "Wi-Fi join code for " + qr.ssid
            Canvas {
                id: canvas
                anchors.fill: parent; anchors.margins: 14
                property var cells: qr.rows
                onCellsChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d")
                    ctx.reset()
                    const n = cells.length
                    if (!n) return
                    const s = Math.floor(width / n), off = Math.floor((width - s * n) / 2)
                    ctx.fillStyle = Theme.onTint
                    for (let y = 0; y < n; y++)
                        for (let x = 0; x < n; x++)
                            if (cells[y][x] === "1") ctx.fillRect(off + x * s, off + y * s, s, s)
                }
            }
            MonoEye { anchors.centerIn: parent; running: gen.running }
        }
        Text {
            visible: qr.error === "" && qr.ssid !== ""
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            textFormat: Text.PlainText
            text: qr.ssid
            font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold
            color: Theme.text
            elide: Text.ElideRight
            renderType: Text.NativeRendering
        }
        Text {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: qr.error !== "" ? qr.error : "Point a phone camera at the code to join."
            font.family: Theme.font; font.pixelSize: 11
            color: qr.error !== "" ? Theme.red : Theme.subtext
            wrapMode: Text.WordWrap
            renderType: Text.NativeRendering
        }
    }
}
