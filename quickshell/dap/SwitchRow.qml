import QtQuick
import QtQuick.Layouts

// Row with a title, a hint and an on/off switch, in the PickRow style.
Rectangle {
    id: sw
    property string title: ""
    property string sub: ""
    property bool checked: false
    signal toggled()

    Layout.fillWidth: true
    implicitHeight: 48
    radius: 14
    opacity: enabled ? 1 : 0.55
    color: m.containsMouse && enabled ? Theme.tileHover : Theme.tile
    Behavior on color { ColorAnimation { duration: 120 } }
    border.width: activeFocus ? 1 : 0
    border.color: Theme.accent
    activeFocusOnTab: true
    Keys.onSpacePressed: sw.toggled()
    Keys.onReturnPressed: sw.toggled()
    Accessible.role: Accessible.CheckBox
    Accessible.name: title
    Accessible.checked: checked

    RowLayout {
        anchors.fill: parent; anchors.leftMargin: 14; anchors.rightMargin: 14
        spacing: 8
        ColumnLayout {
            Layout.fillWidth: true; spacing: 1
            Text { Layout.fillWidth: true; text: sw.title; font.family: Theme.font; font.pixelSize: 13; font.weight: Font.DemiBold; color: Theme.text; elide: Text.ElideRight; renderType: Text.NativeRendering }
            Text { Layout.fillWidth: true; text: sw.sub; visible: text !== ""; font.family: Theme.font; font.pixelSize: 11; color: Theme.subtext; elide: Text.ElideRight; renderType: Text.NativeRendering }
        }
        Rectangle {
            Layout.preferredWidth: 36; Layout.preferredHeight: 20; radius: 10
            color: sw.checked ? Theme.accent : Theme.stroke
            Behavior on color { ColorAnimation { duration: 160 } }
            Rectangle {
                width: 16; height: 16; radius: 8; y: 2
                x: sw.checked ? 18 : 2
                color: sw.checked ? Theme.onTint : Theme.text
                Behavior on x { NumberAnimation { duration: 180; easing.type: Easing.OutExpo } }
            }
        }
    }
    MouseArea { id: m; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: sw.toggled() }
}
