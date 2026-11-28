// Restart and power off need a second click.

import QtQuick
import Quickshell

Item {
    id: triad
    implicitWidth: buttons.width
    implicitHeight: buttons.height

    // "" | "restart" | "power"
    property string armed: ""

    function press(kind) {
        if (kind === "sleep") {
            armed = ""
            run(kind)
        } else if (armed === kind) {
            armed = ""
            run(kind)
        } else {
            armed = kind
            disarm.restart()
        }
    }

    function run(kind) {
        var verb = kind === "sleep" ? "suspend" : kind === "restart" ? "reboot" : "poweroff"
        Quickshell.execDetached(["systemctl", verb])
    }

    Timer {
        id: disarm
        interval: 3000
        onTriggered: triad.armed = ""
    }

    Text {
        anchors.right: buttons.left
        anchors.rightMargin: 16
        anchors.verticalCenter: buttons.verticalCenter
        renderType: Text.NativeRendering
        text: triad.armed === "restart" ? "Click again to restart"
            : triad.armed === "power" ? "Click again to power off" : ""
        font.family: root.fontItalic2
        font.italic: true
        font.pixelSize: 17
        color: root.colWrong
        opacity: triad.armed !== "" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
    }

    component PowerBtn: Rectangle {
        property string kind: "power"
        readonly property bool isArmed: triad.armed === kind

        width: 42; height: 42
        radius: 6
        color: isArmed ? Qt.rgba(0.85, 0.56, 0.54, 0.10)
             : hov.containsMouse ? Qt.rgba(0.53, 0.69, 0.54, 0.06) : "transparent"
        border.color: isArmed ? root.colWrong
                    : hov.containsMouse ? Qt.rgba(0.53, 0.69, 0.54, 0.5) : root.hairline
        border.width: 1
        Behavior on color        { ColorAnimation { duration: 200 } }
        Behavior on border.color { ColorAnimation { duration: 200 } }

        Text {
            anchors.centerIn: parent
            // No PUA fallback in Quickshell
            font.family: "Iosevka Nerd Font"
            font.pixelSize: 22
            renderType: Text.NativeRendering
            color: parent.isArmed ? root.colWrong
                 : hov.containsMouse ? root.accent : root.colInkSoft
            text: {
                if (kind === "power") return "⏻"
                if (kind === "restart") return ""
                if (kind === "sleep") return "\u{f0f65}"
                return ""
            }
        }

        MouseArea {
            id: hov
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: triad.press(parent.kind)
        }
    }

    Row {
        id: buttons
        spacing: 10
        PowerBtn { kind: "sleep" }
        PowerBtn { kind: "restart" }
        PowerBtn { kind: "power" }
    }
}
