// Session lock. Start it through bin/lock, which allows one instance.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: shell

    Auth { id: authService }

    WlSessionLock {
        id: sessionLock
        locked: true

        // One per screen, shared auth
        WlSessionLockSurface {
            color: "#07090b"

            LockSurface {
                anchors.fill: parent
                auth: authService
                onUnlockFinished: shell.unlock()
            }
        }
    }

    // First to finish fading unlocks
    function unlock() {
        if (!sessionLock.locked) return
        sessionLock.locked = false
        quitTimer.start()
    }

    // Compositor drops the lock first
    Timer {
        id: quitTimer
        interval: 200
        onTriggered: Qt.quit()
    }

    // bin/lock wake, after sleep
    IpcHandler {
        target: "lock"
        function wake(): void { authService.wake() }
    }

    Component.onCompleted: authService.reset()
}
