// Lock preview, no session lock. Closes after 20 s.
// Run: qs -p ~/.config/quickshell/lock/preview.qml

import QtQuick
import Quickshell
import Quickshell.Wayland

ShellRoot {
    Auth { id: authService }

    PanelWindow {
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        WlrLayershell.namespace: "stellarium-lock-preview"
        color: "#07090b"

        LockSurface {
            anchors.fill: parent
            auth: authService
            onUnlockFinished: Qt.quit()
        }
    }

    Timer {
        interval: 20000
        running: true
        onTriggered: Qt.quit()
    }

    Component.onCompleted: authService.reset()
}
