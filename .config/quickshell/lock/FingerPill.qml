import QtQuick

// One dot per try left.
Item {
    id: pill
    width: 100
    height: 35

    property int triesLeft: 3
    property int maxTries: 3
    property bool listening: false
    property bool dead: false

    Rectangle {
        anchors.centerIn: parent
        width: content.width + 32
        height: 31
        radius: 2
        color: Qt.rgba(236/255, 230/255, 214/255, 0.05)
        border.color: pill.listening ? root.accent : Qt.rgba(236/255, 230/255, 214/255, 0.42)
        border.width: 1
        Behavior on border.color { ColorAnimation { duration: 300 } }

        Row {
            id: content
            anchors.centerIn: parent
            spacing: 8

            Text {
                anchors.verticalCenter: parent.verticalCenter
                renderType: Text.NativeRendering
                text: "\u{f0237}"
                font.family: "Iosevka Nerd Font"
                font.pixelSize: 15
                color: pill.listening ? root.accent : root.colInkWhisper
                Behavior on color { ColorAnimation { duration: 300 } }

                SequentialAnimation on opacity {
                    running: pill.listening
                    loops: Animation.Infinite
                    onRunningChanged: if (!running) parent.opacity = 1
                    NumberAnimation { to: 0.45; duration: 1400; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.0;  duration: 1400; easing.type: Easing.InOutSine }
                }
            }

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4
                visible: !pill.dead
                Repeater {
                    model: pill.maxTries
                    delegate: Rectangle {
                        width: 5; height: 5; radius: 2.5
                        color: index < pill.triesLeft ? root.accent : root.colInkWhisper
                        Behavior on color { ColorAnimation { duration: 200 } }
                    }
                }
            }
        }
    }
}
