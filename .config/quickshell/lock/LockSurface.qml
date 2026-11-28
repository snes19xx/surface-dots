// One per screen, rebuilt from the SDDM theme's Main.qml.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "theme" as Theme

Rectangle {
    id: root
    color: "#07090b"

    required property var auth
    signal unlockFinished()

    // Palette
    readonly property color colInk:        "#ece6d6"
    readonly property color colInkSoft:    "#c8c1b2"
    readonly property color colInkFaint:   "#8d8676"
    readonly property color colInkWhisper: "#5a5648"
    readonly property color colWrong:      "#d99089"

    readonly property color accentDeep: "#61886a"
    readonly property color accent:     "#61886a"

    readonly property color hairline:       Qt.rgba(0.93, 0.90, 0.84, 0.18)
    readonly property color hairlineStrong: Qt.rgba(0.93, 0.90, 0.84, 0.42)

    // your longitude, as in lib/weather.sh
    readonly property real observerLon: 0

    property string currentView: "lock"
    // "idle" | "typing" | "auth" | "ok" | "wrong"
    property string authState: "idle"
    property string statusMessage: ""
    // "" | "rejected" | "ok"
    property string fingerFeedback: ""

    // Prompt hides after 15 s
    IdleMonitor {
        id: idle
        timeout: 15
        // Videos shouldn't keep it awake
        respectInhibitors: false
    }
    // Resume isn't input
    Timer {
        id: wakeHold
        interval: 15000
    }
    readonly property bool promptAwake: !idle.isIdle || wakeHold.running

    // Fonts from the SDDM theme
    readonly property string sddmTheme: "file:///usr/share/sddm/themes/stellarium/"
    FontLoader { id: serifLoader;         source: root.sddmTheme + "fonts/EBGaramond-Regular.ttf" }
    FontLoader { id: italic2Loader;       source: root.sddmTheme + "fonts/Lora-Italic-VariableFont_wght.ttf" }
    FontLoader { id: monoLoader;          source: root.sddmTheme + "fonts/cmu.typewriter-text-variable-width-medium.ttf" }
    FontLoader { id: displayLoader;       source: root.sddmTheme + "assets/Fraunces.ttf" }
    FontLoader { id: displayItalicLoader; source: root.sddmTheme + "assets/Fraunces-Italic.ttf" }

    readonly property string fontSerif:         serifLoader.name         || "EB Garamond"
    readonly property string fontItalic2:       italic2Loader.name       || "Lora"
    readonly property string fontMono:          monoLoader.name          || "CMU Typewriter Text Variable Width"
    readonly property string fontDisplay:       displayLoader.name       || "Fraunces"
    readonly property string fontDisplayItalic: displayItalicLoader.name || "Fraunces"

    // Clock
    property date now: new Date()
    Timer {
        interval: 1000 - (new Date().getMilliseconds())
        running: true
        repeat: true
        onTriggered: {
            root.now = new Date()
            interval = 1000 - (new Date().getMilliseconds())
        }
    }

    Connections {
        target: root.auth

        function onUnlocked(method) {
            resetTimer.stop()
            fingerFeedbackTimer.stop()
            root.statusMessage = ""
            root.authState = "ok"
            root.fingerFeedback = "ok"
            fadeOut.start()
        }

        function onFingerRejected(triesLeft) {
            // Last miss opens the card
            if (triesLeft > 0) {
                root.fingerFeedback = "rejected"
                fingerFeedbackTimer.restart()
                return
            }
            root.fingerFeedback = ""
            root.currentView = "login"
            root.statusMessage = "Fingerprint not recognised. Type your passphrase."
            root.authState = "wrong"
            resetTimer.clearPassword = false
            resetTimer.restart()
        }

        function onPasswordRejected() {
            root.statusMessage = "Wrong passphrase. Try again."
            root.authState = "wrong"
            resetTimer.clearPassword = true
            resetTimer.restart()
        }

        function onWoke() {
            wakeHold.restart()
        }
    }

    Timer {
        id: resetTimer
        property bool clearPassword: false
        interval: 1600
        onTriggered: {
            root.authState = "idle"
            root.statusMessage = ""
            if (clearPassword) loginPage.clearPassword()
        }
    }

    Timer {
        id: fingerFeedbackTimer
        interval: 2200
        onTriggered: root.fingerFeedback = ""
    }

    // Short, unlock happens right after
    SequentialAnimation {
        id: fadeOut
        NumberAnimation { target: stage; property: "opacity"; to: 0; duration: 150; easing.type: Easing.OutCubic }
        ScriptAction { script: root.unlockFinished() }
    }

    // Reloads when the file changes
    readonly property string wallpaperPath: Quickshell.shellDir + "/background/background.jpg"
    property int wallpaperRev: 0
    property bool wallpaperExists: false
    readonly property bool hasWallpaper: wallpaper.status === Image.Ready

    FileView {
        id: wallpaperFile
        path: root.wallpaperPath
        watchChanges: true
        printErrors: false
        onLoaded: root.wallpaperExists = true
        onLoadFailed: root.wallpaperExists = false
        onFileChanged: {
            reload()
            wallpaperRetry.attempts = 0
            root.wallpaperRev++
        }
    }

    // Half-written saves fail to decode
    Timer {
        id: wallpaperRetry
        property int attempts: 0
        interval: 800
        onTriggered: {
            attempts++
            root.wallpaperRev++
        }
    }

    Image {
        id: wallpaper
        anchors.fill: parent
        // Query only busts the cache
        source: root.wallpaperExists ? "file://" + root.wallpaperPath + "?rev=" + root.wallpaperRev : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize.width: root.width
        sourceSize.height: root.height
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 600 } }
        onStatusChanged: {
            if (status === Image.Ready) wallpaperRetry.attempts = 0
            else if (status === Image.Error && wallpaperRetry.attempts < 4) wallpaperRetry.restart()
        }
        // Slow push-in, as in SDDM
        transform: Scale {
            origin.x: wallpaper.width / 2
            origin.y: wallpaper.height / 2
            xScale: root.currentView === "login" ? 1.06 : 1.0
            yScale: root.currentView === "login" ? 1.06 : 1.0
            Behavior on xScale { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
            Behavior on yScale { NumberAnimation { duration: 900; easing.type: Easing.OutCubic } }
        }
    }

    Rectangle {
        anchors.fill: parent
        visible: root.hasWallpaper
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.35) }
            GradientStop { position: 0.4; color: Qt.rgba(0, 0, 0, 0.15) }
            GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.55) }
        }
    }

    // Dim instead of blur
    Rectangle {
        anchors.fill: parent
        visible: root.hasWallpaper
        color: "#000000"
        opacity: root.currentView === "login" ? 0.35 : 0.0
        Behavior on opacity { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
    }

    // Page stack
    Item {
        id: stage
        anchors.fill: parent

        Lockscreen {
            id: lockPage
            width: parent.width
            height: parent.height
            enabled: root.currentView === "lock"
            now: root.now
            fingerTriesLeft: root.auth.fingerTriesLeft
            fingerReady: root.auth.fingerReady
            fingerListening: root.auth.fingerListening
            fingerFeedback: root.fingerFeedback
            promptAwake: root.promptAwake
            y: root.currentView === "login" ? -parent.height * 0.12 : 0
            opacity: root.currentView === "login" ? 0 : 1
            Behavior on y       { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }

            onAdvance: root.currentView = "login"
        }

        Login {
            id: loginPage
            width: parent.width
            height: parent.height
            enabled: root.currentView === "login"
            now: root.now
            currentView: root.currentView
            authState: root.authState
            statusMessage: root.statusMessage
            userName: Quickshell.env("USER") || ""
            fingerTriesLeft: root.auth.fingerTriesLeft
            fingerReady: root.auth.fingerReady
            fingerListening: root.auth.fingerListening
            readerDead: root.auth.readerDead
            fingerFeedback: root.fingerFeedback
            promptAwake: root.promptAwake
            y: root.currentView === "login" ? 0 : parent.height
            opacity: root.currentView === "login" ? 1 : 0
            Behavior on y       { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 500; easing.type: Easing.OutCubic } }

            onRequestBack: {
                root.authState = "idle"
                root.statusMessage = ""
                root.currentView = "lock"
            }
            onAuthStateRequest: function(s) { root.authState = s }
            onSubmitPassword: function(pass) {
                if (root.auth.submitPassword(pass)) {
                    resetTimer.stop()
                    root.statusMessage = ""
                    root.authState = "auth"
                }
            }
        }
    }

    focus: true
    Keys.onPressed: (event) => {
        if (root.currentView === "lock") {
            if (event.key === Qt.Key_Tab) return
            if ((event.text && event.text.length === 1) ||
                event.key === Qt.Key_Return || event.key === Qt.Key_Enter ||
                event.key === Qt.Key_Space  || event.key === Qt.Key_Down) {
                root.currentView = "login"
                event.accepted = true
            }
        } else if (event.key === Qt.Key_Escape) {
            root.authState = "idle"
            root.statusMessage = ""
            loginPage.clearPassword()
            root.currentView = "lock"
            event.accepted = true
        }
    }

    onCurrentViewChanged: if (currentView === "lock") root.forceActiveFocus()

    MouseArea {
        anchors.fill: parent
        enabled: root.currentView === "lock"
        z: -1
        onClicked: root.currentView = "login"
    }

    Component.onCompleted: forceActiveFocus()
}
