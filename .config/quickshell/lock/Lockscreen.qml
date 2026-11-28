// Clock view, from the SDDM theme.

import QtQuick
import QtQuick.Effects

Item {
    id: lock

    property date now: new Date()
    property int fingerTriesLeft: 3
    property bool fingerReady: true
    property bool fingerListening: false
    property string fingerFeedback: ""
    property bool promptAwake: true
    signal advance()

    readonly property string fMono:          root.fontMono
    readonly property string fItalic2:       root.fontItalic2
    readonly property string fDisplay:       root.fontDisplay
    readonly property string fDisplayItalic: root.fontDisplayItalic

    readonly property real padV: Math.max(36, Math.min(72, lock.height * 0.05))
    readonly property real padH: Math.max(36, Math.min(84, lock.width  * 0.05))

    MouseArea {
        anchors.fill: parent
        onClicked: lock.advance()
    }

    Item {
        id: titleBlock
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -40
        width: parent.width - lock.padH * 2
        height: childrenRect.height

        // Readable over bright wallpapers
        layer.enabled: root.hasWallpaper
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: "#000000"
            shadowOpacity: 0.85
            shadowBlur: 1.0
            blurMax: 48
            shadowHorizontalOffset: 0
            shadowVerticalOffset: 0
        }

        Row {
            id: clockRow
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: lock.width * 0.005
            property real clockPx: Math.max(120, Math.min(175, lock.width * 0.160))

            Text {
                id: hhText
                renderType: Text.NativeRendering
                font.family: lock.fDisplay
                font.pixelSize: clockRow.clockPx
                font.weight: Font.Light
                font.letterSpacing: -clockRow.clockPx * 0.05
                color: root.colInk
                lineHeight: 0.90
                text: Qt.formatTime(lock.now, "HH")
            }
            Text {
                renderType: Text.NativeRendering
                anchors.baseline: hhText.baseline
                font.family: lock.fDisplay
                font.pixelSize: clockRow.clockPx
                font.weight: Font.Light
                color: root.colInkFaint
                lineHeight: 0.90
                text: ":"
            }
            Text {
                renderType: Text.NativeRendering
                anchors.baseline: hhText.baseline
                font.family: lock.fDisplayItalic
                font.pixelSize: clockRow.clockPx
                font.italic: true
                font.weight: Font.Light
                color: root.accent
                lineHeight: 0.90
                text: Qt.formatTime(lock.now, "mm")
            }
        }

        Text {
            renderType: Text.NativeRendering
            anchors.top: clockRow.bottom
            anchors.topMargin: Math.max(22, Math.min(36, lock.height * 0.026))
            anchors.horizontalCenter: parent.horizontalCenter
            font.family: lock.fItalic2
            font.italic: true
            font.pixelSize: Math.max(26, Math.min(40, lock.width * 0.043))
            font.weight: Font.Normal
            color: root.colInkSoft
            horizontalAlignment: Text.AlignHCenter
            text: Qt.formatDate(lock.now, "dddd, d MMMM yyyy")
        }
    }

    FingerPrompt {
        anchors.top: parent.top
        anchors.topMargin: lock.padV
        anchors.horizontalCenter: parent.horizontalCenter
        feedback: lock.fingerFeedback
        triesLeft: lock.fingerTriesLeft
        listening: lock.fingerListening
        awake: lock.promptAwake
        // Hidden once the reader fails
        opacity: lock.fingerReady || lock.fingerFeedback !== "" ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 400 } }
    }

    StatusLine {
        anchors.left: footer.left
        anchors.bottom: footer.top
        anchors.bottomMargin: 14
    }

    Item {
        id: footer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: lock.padH
        anchors.rightMargin: lock.padH
        anchors.bottomMargin: lock.padV
        height: 48

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14
            visible: !nowPlaying.active

            Rectangle {
                width: 18; height: 1
                color: root.accentDeep
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                renderType: Text.NativeRendering
                anchors.verticalCenter: parent.verticalCenter
                text: "press any key, click, or swipe to continue"
                font.family: lock.fMono
                font.pixelSize: 27
                color: root.colInkSoft
            }
            Rectangle {
                width: 12; height: 22
                color: root.accent
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 2
                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    NumberAnimation { to: 1; duration: 0 }
                    PauseAnimation { duration: 580 }
                    NumberAnimation { to: 0; duration: 0 }
                    PauseAnimation { duration: 470 }
                }
            }
        }

        // Replaces the prompt during playback
        NowPlaying {
            id: nowPlaying
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: implicitWidth
            maxWidth: parent.width * 0.45
            visible: active
        }

        PowerButtons {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
