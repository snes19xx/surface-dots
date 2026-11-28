// Login card, from the SDDM theme, with a fingerprint pill.

import QtQuick
import QtQuick.Controls
import "theme" as Theme

Item {
    id: loginRoot

    property string userName: ""
    property date now
    property string currentView: "lock"
    property string authState: "idle"
    property string statusMessage: ""

    property int fingerTriesLeft: 3
    property bool fingerReady: true
    property bool fingerListening: false
    property bool readerDead: false
    property string fingerFeedback: ""
    property bool promptAwake: true

    property string passwordText: pwField.text

    signal requestBack()
    signal authStateRequest(string state)
    signal submitPassword(string pass)

    function clearPassword() {
        pwField.text = ""
    }

    readonly property string fSerif:  root.fontSerif
    readonly property string fMono:   root.fontMono

    readonly property var shapeKeys: [
        "star","crescent","saturn","sun","ring",
        "sparkle","nova","planet","halo"
    ]

    onCurrentViewChanged: if (currentView === "login") focusTimer.start()

    Timer {
        id: focusTimer
        interval: 720
        onTriggered: pwField.forceActiveFocus()
    }

    // Top Header
    Item {
        id: header
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: Math.max(28, Math.min(56, loginRoot.height * 0.04))
        anchors.leftMargin: Math.max(36, Math.min(84, loginRoot.width * 0.05))
        anchors.rightMargin: Math.max(36, Math.min(84, loginRoot.width * 0.05))
        height: 72

        Button {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            background: Item {}
            contentItem: Row {
                spacing: 14
                Rectangle { width: 22; height: 1; color: root.colInkSoft; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    renderType: Text.NativeRendering
                    text: "return to lock"
                    font.family: loginRoot.fMono
                    font.pixelSize: 25
                    color: root.colInkSoft
                }
            }
            onClicked: loginRoot.requestBack()
            hoverEnabled: true
            opacity: hovered ? 1 : 0.8
        }

        Theme.StatusEmblem {
            anchors.centerIn: parent
            state: loginRoot.authState
            accent: root.accent
        }
    }

    // Hidden while typing, except misses
    FingerPrompt {
        anchors.top: header.bottom
        anchors.topMargin: 4
        anchors.horizontalCenter: parent.horizontalCenter
        feedback: loginRoot.fingerFeedback
        triesLeft: loginRoot.fingerTriesLeft
        listening: loginRoot.fingerListening
        awake: loginRoot.promptAwake
        opacity: feedback !== ""
                 || (loginRoot.fingerReady && pwField.text.length === 0 && loginRoot.authState !== "ok") ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 420; easing.type: Easing.OutCubic } }
    }

    // Center Card
    Item {
        id: cardContainer
        anchors.centerIn: parent
        width: Math.min(520, parent.width * 0.92)
        height: cardContent.height + 112

        SequentialAnimation on x {
            id: cardShake
            running: false
            NumberAnimation { from: cardContainer.x; to: cardContainer.x - 6; duration: 80 }
            NumberAnimation { from: cardContainer.x - 6; to: cardContainer.x + 6; duration: 80 }
            NumberAnimation { from: cardContainer.x + 6; to: cardContainer.x - 4; duration: 80 }
            NumberAnimation { from: cardContainer.x - 4; to: cardContainer.x; duration: 80 }
        }

        Connections {
            target: loginRoot
            function onAuthStateChanged() {
                if (loginRoot.authState === "wrong") cardShake.start()
            }
        }

        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(12/255, 14/255, 16/255, 0.78)
            border.color: root.hairline
            border.width: 1
            clip: true

            SkyPlate {
                anchors.fill: parent
                // Pole on the avatar's centre
                poleY: cardContent.y + 53
                now: loginRoot.now
                longitude: root.observerLon
                ink: root.colInk
            }
        }

        Column {
            id: cardContent
            anchors.centerIn: parent
            width: parent.width - 112

            Item {
                width: parent.width; height: 106 + 24
                Theme.Avatar {
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                }
            }

            Text {
                renderType: Text.NativeRendering
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                font.family: loginRoot.fSerif
                font.pixelSize: Math.max(31, Math.min(39, loginRoot.width * 0.026))
                color: root.colInk
                lineHeight: 1.1
                textFormat: Text.RichText
                text: "Welcome back, <i style='color:" + root.accent + "'>" + loginRoot.userName + "</i>."
                padding: 0; bottomPadding: 28
            }

            Item {
                width: parent.width; height: 35 + 31
                FingerPill {
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    triesLeft: loginRoot.fingerTriesLeft
                    listening: loginRoot.fingerListening
                    dead: loginRoot.readerDead
                }
            }

            // Password Row
            Row {
                width: parent.width
                height: 48
                spacing: 15

                Rectangle {
                    width: parent.width - 48 - 15
                    height: parent.height
                    color: "transparent"
                    readonly property color ruleColor: loginRoot.authState === "wrong" ? root.colWrong : root.colInkSoft
                    Rectangle {
                        anchors.bottom: parent.bottom
                        width: parent.width; height: 1
                        color: parent.ruleColor
                        Behavior on color { ColorAnimation { duration: 200 } }
                    }

                    // Glyph row draws the input
                    TextField {
                        id: pwField
                        anchors.fill: parent
                        color: "transparent"
                        selectionColor: "transparent"
                        selectedTextColor: "transparent"
                        background: Item {}
                        echoMode: TextInput.Normal
                        font.pixelSize: 20
                        font.family: loginRoot.fMono
                        font.letterSpacing: 2
                        enabled: loginRoot.authState !== "ok"

                        Timer {
                            id: typingTimer
                            interval: 1100
                            onTriggered: {
                                if (loginRoot.authState === "typing") loginRoot.authStateRequest("idle")
                            }
                        }

                        onTextChanged: {
                            if (loginRoot.authState !== "auth" && loginRoot.authState !== "ok") {
                                loginRoot.authStateRequest("typing")
                                typingTimer.restart()
                            }
                        }

                        Keys.onPressed: (event) => {
                            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                submitBtn.clicked()
                                event.accepted = true
                            }
                        }
                    }

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        property int selStart: Math.min(pwField.selectionStart, pwField.selectionEnd)
                        property int selEnd:   Math.max(pwField.selectionStart, pwField.selectionEnd)
                        x: Math.min(selStart, 15) * 22
                        width: (Math.min(selEnd, 15) - Math.min(selStart, 15)) * 22
                        height: 26
                        color: Qt.rgba(135/255, 176/255, 138/255, 0.4)
                        visible: pwField.selectedText.length > 0
                    }

                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        anchors.left: parent.left
                        spacing: 2

                        Text {
                            renderType: Text.NativeRendering
                            visible: pwField.text.length === 0
                            text: "passphrase"
                            font.family: loginRoot.fSerif
                            font.pixelSize: 18
                            color: root.colInkWhisper
                            font.letterSpacing: 0.64
                        }

                        Repeater {
                            model: Math.min(pwField.text.length, 15)
                            delegate: Theme.ShapeGlyph {
                                kind: loginRoot.shapeKeys[(index * 5 + ((index % 4) * 3) + 1) % loginRoot.shapeKeys.length]
                                size: 20
                                color: root.colInk

                                Component.onCompleted: {
                                    if (index === pwField.text.length - 1) {
                                        popInScale.start()
                                        popInOpacity.start()
                                    }
                                }

                                ScaleAnimator on scale { id: popInScale; from: 0.5; to: 1.0; duration: 240; easing.type: Easing.OutBack; running: false }
                                OpacityAnimator on opacity { id: popInOpacity; from: 0; to: 1.0; duration: 240; running: false }
                            }
                        }

                        Rectangle {
                            visible: pwField.text.length > 0
                            width: 2; height: 24
                            color: root.accent
                            anchors.verticalCenter: parent.verticalCenter
                            SequentialAnimation on opacity {
                                loops: Animation.Infinite
                                NumberAnimation { to: 1; duration: 0 }
                                PauseAnimation { duration: 500 }
                                NumberAnimation { to: 0; duration: 0 }
                                PauseAnimation { duration: 500 }
                            }
                        }
                    }
                }

                Button {
                    id: submitBtn
                    width: 48; height: 48
                    padding: 0
                    enabled: pwField.text.length > 0 && loginRoot.authState !== "auth" && loginRoot.authState !== "ok"

                    background: Rectangle {
                        radius: 2
                        color: pwField.text.length > 0 ? root.accentDeep : "transparent"
                        border.color: pwField.text.length > 0 ? root.accent : root.hairlineStrong
                        border.width: 1
                        Behavior on color { ColorAnimation { duration: 200 } }
                        Behavior on border.color { ColorAnimation { duration: 200 } }
                    }

                    contentItem: Item {
                        Canvas {
                            anchors.centerIn: parent
                            width: 16; height: 16
                            property color strokeColor: pwField.text.length > 0 ? "#ffffff" : root.colInkFaint
                            onStrokeColorChanged: requestPaint()
                            onPaint: {
                                var ctx = getContext("2d"); ctx.reset();
                                ctx.strokeStyle = strokeColor;
                                ctx.lineWidth = 1.5;
                                ctx.lineCap = "round";
                                ctx.lineJoin = "round";
                                ctx.beginPath(); ctx.moveTo(3, 8); ctx.lineTo(13, 8); ctx.stroke();
                                ctx.beginPath(); ctx.moveTo(9, 4); ctx.lineTo(13, 8); ctx.lineTo(9, 12); ctx.stroke();
                            }
                        }
                    }

                    onClicked: {
                        if (pwField.text.length === 0) return
                        typingTimer.stop()
                        loginRoot.submitPassword(pwField.text)
                    }
                }
            }

            // Sub-line status
            Text {
                renderType: Text.NativeRendering
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                lineHeight: 1.3
                font.family: root.fontItalic2
                font.italic: true
                font.pixelSize: 15
                topPadding: 16

                text: {
                    if (loginRoot.statusMessage !== "") {
                        var c = loginRoot.authState === "wrong" ? root.colWrong : root.colInkSoft
                        return "<font color='" + c + "'>" + loginRoot.statusMessage + "</font>"
                    }
                    if (loginRoot.authState === "auth") return "<font color='" + root.accent + "'>Checking…</font>"
                    if (loginRoot.authState === "ok") return "<font color='" + root.accent + "'>Unlocked.</font>"
                    var hint = loginRoot.fingerReady ? "Touch the sensor or type your passphrase." : "Type your passphrase to unlock."
                    return "<font color='" + root.colInkFaint + "'>" + hint + "</font>"
                }
            }
        }
    }

    // Footer
    Item {
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottomMargin: Math.max(36, Math.min(84, loginRoot.width * 0.05))
        anchors.leftMargin: Math.max(36, Math.min(84, loginRoot.width * 0.05))
        anchors.rightMargin: Math.max(36, Math.min(84, loginRoot.width * 0.05))
        height: 48

        Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: 14

            Text {
                renderType: Text.NativeRendering
                anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatTime(loginRoot.now, "HH:mm") + " · " + Qt.formatDate(loginRoot.now, "dddd, d MMMM yyyy")
                font.family: loginRoot.fMono
                font.pixelSize: 25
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

        PowerButtons {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
        }
    }
}
