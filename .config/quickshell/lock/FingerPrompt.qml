import QtQuick

// Touch unlocks from either view, no card needed.
Item {
    id: prompt

    // "" | "rejected" | "ok"
    property string feedback: ""
    property int triesLeft: 3
    property bool listening: false
    // Idle hides phrases, not misses
    property bool awake: true
    readonly property bool showTitle: awake || feedback !== ""

    implicitWidth: column.width
    implicitHeight: column.height

    readonly property color tone: feedback === "rejected" ? root.colWrong
                                : feedback === "ok" ? root.accent
                                : root.colInkSoft

    onFeedbackChanged: if (feedback === "rejected") shake.restart()
    onAwakeChanged: if (awake) title.phraseIndex = 0

    Column {
        id: column
        spacing: 2
        transform: Translate { id: nudge }

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            height: 36
            spacing: prompt.showTitle ? 10 : 0
            Behavior on spacing { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }

            Text {
                id: glyph
                anchors.verticalCenter: parent.verticalCenter
                renderType: Text.NativeRendering
                text: "\u{f0237}"
                font.family: "Iosevka Nerd Font"
                font.pixelSize: 20
                color: prompt.feedback !== "" ? prompt.tone
                     : prompt.listening ? root.accent : root.colInkFaint
                Behavior on color { ColorAnimation { duration: 240 } }

                SequentialAnimation on opacity {
                    running: prompt.listening && prompt.feedback === ""
                    loops: Animation.Infinite
                    onRunningChanged: if (!running) glyph.opacity = 1
                    NumberAnimation { to: 0.4; duration: 1400; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1.0; duration: 1400; easing.type: Easing.InOutSine }
                }
            }

            // Zero width centres the icon
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: prompt.showTitle ? title.implicitWidth : 0
                height: title.implicitHeight
                clip: true
                opacity: prompt.showTitle ? 1 : 0
                Behavior on width   { NumberAnimation { duration: 450; easing.type: Easing.OutCubic } }
                Behavior on opacity { NumberAnimation { duration: 350 } }

                Text {
                    id: title
                    renderType: Text.NativeRendering
                    property int phraseIndex: 0
                    readonly property var phrases: ["Looking for you…", "Hello there…", "Just a moment…"]
                    text: prompt.feedback === "rejected" ? "Couldn't identify you"
                        : prompt.feedback === "ok" ? "Welcome back"
                        : phrases[phraseIndex]
                    font.family: root.fontItalic2
                    font.italic: true
                    font.pixelSize: 20
                    color: prompt.tone
                    Behavior on color { ColorAnimation { duration: 240 } }

                    SequentialAnimation {
                        running: prompt.feedback === "" && prompt.visible && prompt.awake
                        loops: Animation.Infinite
                        onRunningChanged: if (!running) title.opacity = 1
                        PauseAnimation  { duration: 3000 }
                        NumberAnimation { target: title; property: "opacity"; to: 0; duration: 360; easing.type: Easing.OutCubic }
                        ScriptAction    { script: title.phraseIndex = (title.phraseIndex + 1) % title.phrases.length }
                        NumberAnimation { target: title; property: "opacity"; to: 1; duration: 360; easing.type: Easing.InCubic }
                    }
                }
            }
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: prompt.feedback === "rejected"
            renderType: Text.NativeRendering
            text: "Try again. " + prompt.triesLeft + (prompt.triesLeft === 1 ? " try" : " tries") + " left."
            font.family: root.fontItalic2
            font.italic: true
            font.pixelSize: 14
            color: root.colWrong
        }
    }

    SequentialAnimation {
        id: shake
        NumberAnimation { target: nudge; property: "x"; to: -6; duration: 70 }
        NumberAnimation { target: nudge; property: "x"; to: 6;  duration: 70 }
        NumberAnimation { target: nudge; property: "x"; to: -3; duration: 70 }
        NumberAnimation { target: nudge; property: "x"; to: 0;  duration: 70 }
    }
}
