// Album art is the play/pause button.

import QtQuick
import Quickshell.Services.Mpris

Item {
    id: np

    property real maxWidth: 600

    // Playing first, else paused track
    readonly property var player: {
        var ps = Mpris.players.values
        for (var i = 0; i < ps.length; i++) if (ps[i].isPlaying) return ps[i]
        for (var j = 0; j < ps.length; j++) if (ps[j].trackTitle) return ps[j]
        return null
    }

    // Paused from here, still shown
    property bool pausedHere: false
    readonly property bool playing: player !== null && player.isPlaying
    onPlayingChanged: if (playing) pausedHere = false
    readonly property bool active: player !== null && player.trackTitle !== "" && (playing || pausedHere)

    implicitWidth: Math.min(art.width + 16 + Math.max(title.implicitWidth, artist.implicitWidth), maxWidth)
    implicitHeight: art.height

    Rectangle {
        id: art
        width: 48; height: 48
        radius: 3
        color: Qt.rgba(1, 1, 1, 0.04)
        border.color: root.hairline
        border.width: 1
        clip: true

        Image {
            id: cover
            anchors.fill: parent
            anchors.margins: 1
            source: np.player ? np.player.trackArtUrl : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: 96
            sourceSize.height: 96
        }

        Text {
            anchors.centerIn: parent
            visible: cover.status !== Image.Ready
            renderType: Text.NativeRendering
            text: "\u{f075a}"
            font.family: "Iosevka Nerd Font"
            font.pixelSize: 20
            color: root.colInkFaint
        }

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(0, 0, 0, 0.55)
            opacity: artArea.containsMouse || !np.playing ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 160 } }

            Text {
                anchors.centerIn: parent
                renderType: Text.NativeRendering
                text: np.playing ? "\u{f03e4}" : "\u{f040a}"
                font.family: "Iosevka Nerd Font"
                font.pixelSize: 22
                color: root.colInk
            }
        }

        MouseArea {
            id: artArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                if (!np.player || !np.player.canTogglePlaying) return
                if (np.playing) np.pausedHere = true
                np.player.togglePlaying()
            }
        }
    }

    Column {
        anchors.left: art.right
        anchors.leftMargin: 16
        anchors.right: parent.right
        anchors.verticalCenter: art.verticalCenter
        spacing: 2

        Text {
            id: title
            width: parent.width
            renderType: Text.NativeRendering
            elide: Text.ElideRight
            text: np.player ? np.player.trackTitle : ""
            font.family: root.fontItalic2
            font.italic: true
            font.pixelSize: 21
            color: root.colInkSoft
        }
        Text {
            id: artist
            width: parent.width
            renderType: Text.NativeRendering
            elide: Text.ElideRight
            visible: text !== ""
            text: np.player ? np.player.trackArtist : ""
            font.family: root.fontMono
            font.pixelSize: 16
            color: root.colInkFaint
        }
    }
}
