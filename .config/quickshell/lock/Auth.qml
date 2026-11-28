import QtQuick
import Quickshell
import Quickshell.Services.Pam

// Finger and password run as separate PAM conversations.
Scope {
    id: auth

    readonly property int maxFingerTries: 3
    property int fingerTriesLeft: maxFingerTries
    // Reader missing or wedged
    property bool readerDead: false
    readonly property bool fingerReady: fingerTriesLeft > 0 && !readerDead
    readonly property bool fingerListening: finger.active
    readonly property bool checkingPassword: password.active

    signal unlocked(string method)
    signal fingerRejected(int triesLeft)
    signal passwordRejected()
    signal woke()

    // Fresh tries for each lock
    function reset() {
        fingerTriesLeft = maxFingerTries
        readerDead = false
        finger.failedStarts = 0
        startFinger()
    }

    // Reader can wedge after resume
    function wake() {
        readerDead = false
        finger.failedStarts = 0
        if (fingerTriesLeft > 0) {
            if (finger.active) finger.abort()
            retryTimer.restart()
        }
        woke()
    }

    function submitPassword(text) {
        if (password.active || text.length === 0) return false
        password.pending = text
        return password.start()
    }

    function startFinger() {
        if (!fingerReady || finger.active) return
        finger.sawPrompt = false
        if (!finger.start()) finger.startFailed()
    }

    function finish(method) {
        retryTimer.stop()
        finger.abort()
        password.abort()
        unlocked(method)
    }

    PamContext {
        id: finger
        configDirectory: Quickshell.shellDir + "/pam"
        config: "fingerprint"

        property bool sawPrompt: false
        property int failedStarts: 0

        function startFailed() {
            failedStarts++
            if (failedStarts >= 3) auth.readerDead = true
            else retryTimer.restart()
        }

        onPamMessage: {
            if (message.startsWith("Place") || message.startsWith("Swipe")) {
                sawPrompt = true
                failedStarts = 0
            } else if (message.indexOf("match") !== -1) {
                auth.fingerTriesLeft = Math.max(0, auth.fingerTriesLeft - 1)
                auth.fingerRejected(auth.fingerTriesLeft)
            }
        }

        onCompleted: result => {
            if (result === PamResult.Success) {
                auth.finish("finger")
                return
            }
            if (auth.fingerTriesLeft <= 0) return
            // Module timed out, re-arm
            if (sawPrompt) retryTimer.restart()
            else startFailed()
        }

        onError: startFailed()
    }

    Timer {
        id: retryTimer
        interval: 1500
        onTriggered: auth.startFinger()
    }

    PamContext {
        id: password
        configDirectory: Quickshell.shellDir + "/pam"
        config: "password"

        property string pending: ""

        onResponseRequiredChanged: {
            if (!responseRequired) return
            respond(pending)
            pending = ""
        }

        onCompleted: result => {
            if (result === PamResult.Success) auth.finish("password")
            else auth.passwordRejected()
        }

        onError: auth.passwordRejected()
    }
}
