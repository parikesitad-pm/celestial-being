import QtQuick

// Rounded text button. `primary` fills it with `fill` (accent by default) while enabled.
Rectangle {
    id: pb
    property string text: ""
    property bool primary: false
    property color fill: Theme.accent
    signal clicked()
    readonly property bool lit: primary && enabled

    implicitWidth: label.implicitWidth + 28
    implicitHeight: 36
    radius: 18
    opacity: enabled ? 1 : 0.55
    color: lit ? fill : (m.containsMouse && enabled ? Theme.tileHover : Theme.tile)
    Behavior on color { ColorAnimation { duration: 120 } }
    border.width: activeFocus ? 1 : 0
    border.color: Theme.accent
    scale: m.pressed ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    activeFocusOnTab: true
    Keys.onReturnPressed: pb.clicked()
    Keys.onSpacePressed: pb.clicked()
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: pb.clicked()

    Text {
        id: label
        anchors.centerIn: parent
        text: pb.text
        font.family: Theme.font; font.pixelSize: 12; font.weight: Font.DemiBold
        color: pb.lit ? Theme.onTint : Theme.text
        renderType: Text.NativeRendering
    }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: pb.clicked() }
}
