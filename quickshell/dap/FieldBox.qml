import QtQuick
import QtQuick.Layouts

// Labeled text field in the Wi-Fi page style. `secret` hides the text and adds a show/hide eye.
ColumnLayout {
    id: fb
    property alias input: field
    property alias text: field.text
    property alias maxLength: field.maximumLength
    property string label: ""
    property string hint: ""
    property bool secret: false
    property bool revealed: false
    property bool canReveal: true
    signal accepted()
    signal edited()
    signal escaped()
    signal revealToggled()

    Layout.fillWidth: true
    spacing: 4
    Text { text: fb.label; visible: text !== ""; font.family: Theme.font; font.pixelSize: 11; color: Theme.subtext; renderType: Text.NativeRendering }
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 44
        radius: 14
        opacity: fb.enabled ? 1 : 0.55
        color: Theme.tile
        border.width: 1
        border.color: field.activeFocus ? Theme.accent : Theme.stroke
        RowLayout {
            anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 6
            spacing: 6
            TextInput {
                id: field
                Layout.fillWidth: true
                clip: true
                selectByMouse: true
                echoMode: fb.secret && !fb.revealed ? TextInput.Password : TextInput.Normal
                passwordCharacter: "•"
                font.family: Theme.font; font.pixelSize: 13
                color: Theme.text
                selectionColor: Theme.accent; selectedTextColor: Theme.onTint
                renderType: Text.NativeRendering
                Accessible.name: fb.label || fb.hint
                onAccepted: fb.accepted()
                onTextEdited: fb.edited()
                Keys.onEscapePressed: fb.escaped()
                Text {
                    width: field.width
                    visible: field.text === ""
                    text: fb.hint
                    font: field.font
                    color: Theme.subtext
                    elide: Text.ElideRight
                    renderType: Text.NativeRendering
                }
            }
            Rectangle {
                visible: fb.secret
                enabled: fb.canReveal
                opacity: enabled ? 1 : 0.4
                Layout.preferredWidth: 32; Layout.preferredHeight: 32; radius: 16
                color: eye.containsMouse ? Theme.tileHover : "transparent"
                Accessible.role: Accessible.Button
                Accessible.name: fb.revealed ? "Hide password" : "Show password"
                Text { anchors.centerIn: parent; text: Theme.g(fb.revealed ? 0xF0209 : 0xF0208); font.family: Theme.iconFont; font.pixelSize: 16; color: Theme.subtext; renderType: Text.NativeRendering }
                MouseArea { id: eye; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: fb.revealToggled() }
            }
        }
    }
}
