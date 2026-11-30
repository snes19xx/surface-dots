//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Hyprland
import "lib" as Lib
import "bars" as Bars
import "dock" as Dock
import "desktop" as Desktop
import "hub" as SystemHub
import "surface" as SurfaceApp

ShellRoot {
    // Touching the singleton starts the clipboard watchers at launch
    Component.onCompleted: Lib.Clipboard.reload()

    // follows the focused monitor
    Lib.ThemeEngine { id: notifTheme }
    Lib.NotifPopups { theme: notifTheme }

    Variants {
        model: Quickshell.screens
        Scope {
            id: v
            property var modelData

            readonly property bool topStyle: Lib.Configuration.barStyle === "top"
            // every screen binds the same shortcuts
            readonly property bool focused: Hyprland.focusedMonitor
                ? v.modelData && Hyprland.focusedMonitor.name === v.modelData.name
                : v.modelData === Quickshell.screens[0]

            Lib.ThemeEngine {
                id: screenTheme
            }

            Desktop.ScreenBorder {
                id: border
                screen: v.modelData
                visible: !v.topStyle
                theme: screenTheme
                bottomSlide: v.taskBar ? v.taskBar.hiddenPx : 0
            }

            // Held until the settings load
            Loader {
                id: barLoader
                active: Lib.Configuration.ready
                sourceComponent: v.topStyle ? topBarComponent : taskBarComponent
            }

            Component {
                id: taskBarComponent
                Bars.TaskBar {
                    screen: v.modelData
                    drawerOpen: appDrawer.isOpen || wideDrawer.isOpen
                    hubOpen: hubWindow.visible
                    surfaceOpen: surfaceWindow.visible
                    onHasWindowsChanged: border.setTopSidesVisible(!hasWindows)
                    onLauncherClicked: isDockMode ? appDrawer.toggle() : wideDrawer.toggle()
                    onRequestHubToggle: v.toggleHub()
                    onRequestSurfaceToggle: v.toggleSurface()
                }
            }

            // The top bar keeps rofi as its launcher, so the dock drawers stay unused
            Component {
                id: topBarComponent
                Bars.TopBar {
                    screen: v.modelData
                    onRequestHubToggle: v.toggleHub()
                }
            }

            // Bar items that toggle an overlay, so each overlay can leave a hole
            // in its input region over its own toggle
            readonly property var taskBar: (!v.topStyle && barLoader.item) ? barLoader.item : null
            readonly property rect launcherHole: taskBar ? taskBar.launcherRect : Qt.rect(0, 0, 0, 0)
            readonly property rect clockHole: taskBar ? taskBar.clockRect : Qt.rect(0, 0, 0, 0)
            readonly property rect batteryHole: taskBar ? taskBar.batteryRect : Qt.rect(0, 0, 0, 0)

            SurfaceApp.Surface {
                id: surfaceWindow
                screen: v.modelData
                toggleHole: v.batteryHole
            }

            // They share a corner
            Connections {
                target: hubWindow
                function onVisibleChanged() { if (hubWindow.visible) surfaceWindow.close() }
            }
            Connections {
                target: surfaceWindow
                function onVisibleChanged() {
                    if (surfaceWindow.visible && hubWindow.visible) hubWindow.closeAll()
                }
            }

            function toggleSurface() { surfaceWindow.toggle() }

            GlobalShortcut {
                name: "surfaceToggle"
                description: "Toggle Surface"
                onPressed: if (v.focused) v.toggleSurface()
            }

            SystemHub.HubWindow {
                id: hubWindow
                screen: v.modelData
                visible: false
                toggleHole: v.clockHole
            }

            // Display picker, laptop panel only so it does not appear twice
            Loader {
                id: monitorPromptLoader
                active: v.modelData && v.modelData.name === Lib.MonitorService.promptOutput
                sourceComponent: Lib.MonitorPrompt {
                    theme: screenTheme
                    screen: v.modelData
                    onMoreOptionsRequested: {
                        hubWindow.showMonitors()
                        hubWindow.visible = true
                    }
                }
            }

            Connections {
                target: Lib.MonitorService
                function onGuestConnected(mon) {
                    if (monitorPromptLoader.item) monitorPromptLoader.item.open(mon)
                }
                function onKnownConnected(mon) {
                    if (monitorPromptLoader.item) monitorPromptLoader.item.notify(mon)
                }
                function onPairConnected(mons) {
                    if (monitorPromptLoader.item) monitorPromptLoader.item.openPair(mons)
                }
                // Unplugged while the card was still up
                function onMonitorGone(name) {
                    var item = monitorPromptLoader.item
                    if (!item || item.phase === "confirm") return
                    if (item.mon && item.mon.name === name) item.close()
                    else if (item.pair && item.pairMons.some(function (m) { return m.name === name })) item.close()
                }
            }

            Lib.BrightnessOSD {
                theme: screenTheme
                screen: v.modelData
            }
            Lib.VolumeOSD {
                theme: screenTheme
                screen: v.modelData
            }
            Lib.ThemeOSD {
                theme: screenTheme
                screen: v.modelData
            }

            Dock.Drawer {
                id: appDrawer
                screen: v.modelData
                isDarkMode: screenTheme.isDarkMode
                launcherHole: v.launcherHole
            }

            Dock.WideDrawer {
                id: wideDrawer
                screen: v.modelData
                theme: screenTheme
                launcherHole: v.launcherHole
            }

            function toggleHub() {
                if (hubWindow.visible) {
                    // Route through closeAll() so the exit animation plays before hiding
                    hubWindow.closeAll()
                } else {
                    // HubWindow.onVisibleChanged grabs keyboard focus on its inner
                    // Item; PanelWindow itself has no forceActiveFocus().
                    hubWindow.visible = true
                }
            }

            GlobalShortcut {
                name: "hubToggle"
                description: "Toggle hub"
                onPressed: if (v.focused) v.toggleHub()
            }

            // rofi is the launcher in top style, so this only binds for the taskbar
            GlobalShortcut {
                name: "drawerToggle"
                description: "Toggle app drawer"
                onPressed: {
                    if (!v.focused) return
                    if (v.topStyle) Quickshell.execDetached(["bash", "-c",
                        "pkill -x rofi || ~/.config/rofi/launcher.sh"])
                    else wideDrawer.toggle()
                }
            }

            // Picker if an unconfigured screen is waiting, otherwise the hub panel
            GlobalShortcut {
                name: "monitorPicker"
                description: "Display layout"
                onPressed: {
                    if (!v.focused) return
                    var pair = Lib.MonitorService.pendingPair
                    if (pair && monitorPromptLoader.item) {
                        monitorPromptLoader.item.openPair(pair)
                        return
                    }
                    var pending = Lib.MonitorService.pending
                    if (pending && monitorPromptLoader.item) {
                        monitorPromptLoader.item.open(pending)
                    } else {
                        hubWindow.showMonitors()
                        if (!hubWindow.visible) hubWindow.visible = true
                    }
                }
            }
        }
    }
}
