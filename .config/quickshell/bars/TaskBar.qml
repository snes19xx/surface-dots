import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.SystemTray
import Quickshell.Services.Mpris
import Quickshell.Hyprland

import "../lib" as Lib

PanelWindow {
    id: taskbar
    anchors { bottom: true; left: true; right: true }
    height: 50
    margins { bottom: -14 }
    color: "transparent"    
    WlrLayershell.exclusiveZone: autoHide ? 0 : Lib.Configuration.taskbarExclusiveZone
    mask: revealed ? null : triggerRegion

    Region { id: triggerRegion; item: triggerStrip }


    // -----------------------------------------------
    // SIGNALS
    // -----------------------------------------------
        signal launcherClicked()
        signal requestHubToggle()
        signal requestSurfaceToggle()
    
    // -----------------------------------------------
    // STATE MANAGEMENT
    // -----------------------------------------------
        property bool forceDockMode: Lib.Configuration.taskbarForceDockMode

        property bool drawerOpen: false
        property bool hubOpen: false
        property bool surfaceOpen: false
        property double lastLauncherPress: 0

        readonly property bool autoHide: Lib.Configuration.taskbarAutoHide
        // Stops brush-past flicker
        property bool hoverHeld: false
        readonly property bool revealed: !autoHide || hoverHeld || barHover.hovered
            || drawerOpen || hubOpen || surfaceOpen
        readonly property int slideDistance: 40
        property real hiddenPx: revealed ? 0 : slideDistance
        Behavior on hiddenPx { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        property rect launcherRect: Qt.rect(0, 0, 0, 0)
        property rect clockRect: Qt.rect(0, 0, 0, 0)
        property rect batteryRect: Qt.rect(0, 0, 0, 0)
        property bool hitRectsPending: false

        onDrawerOpenChanged: {
            // the click that opened it already ran its own animation
            if (Date.now() - lastLauncherPress < 400) return
            if (isDockMode) dockLauncher.pulse()
            else launchRoot.pulse()
        }

        onIsDockModeChanged: scheduleHitRects()
        onWidthChanged: scheduleHitRects()
        Component.onCompleted: scheduleHitRects()

        function screenRectOf(it) {
            if (!it || !taskbar.screen || it.width <= 0 || it.height <= 0)
                return Qt.rect(0, 0, 0, 0)
            var p = it.mapToItem(null, 0, 0)
            var mb = taskbar.margins ? taskbar.margins.bottom : 0
            var top = taskbar.screen.height - mb - taskbar.height
            return Qt.rect(Math.round(p.x), Math.round(top + p.y),
                           Math.round(it.width), Math.round(it.height))
        }

        function refreshHitRects() {
            launcherRect = screenRectOf(isDockMode ? dockLauncher : launchRoot)
            clockRect = screenRectOf(isDockMode ? clockContainer : wsClockItem)
            batteryRect = screenRectOf(isDockMode ? dockBatteryArea : wsBattery)
        }

        function scheduleHitRects() {
            if (hitRectsPending) return
            hitRectsPending = true
            Qt.callLater(function() {
                hitRectsPending = false
                refreshHitRects()
            })
        }

        function emitLauncherClick() {
            refreshHitRects()
            lastLauncherPress = Date.now()
            taskbar.launcherClicked()
        }

        function emitHubToggle() {
            refreshHitRects()
            taskbar.requestHubToggle()
        }

        function emitSurfaceToggle() {
            refreshHitRects()
            taskbar.requestSurfaceToggle()
        }

        property bool isDockMode: false
        property bool hasWindows: false
        property int activeWsId: Hyprland.focusedMonitor?.activeWorkspace?.id ?? 1
        property bool isDarkMode: theme.isDarkMode

        // Shared clock state
        property string clockTime: Qt.formatDateTime(new Date(), "h:mm AP")
        property string clockDate: Qt.formatDateTime(new Date(), "ddd, MMM d")

    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: {
            var now = new Date()
            taskbar.clockTime = Qt.formatDateTime(now, "h:mm AP")
            taskbar.clockDate = Qt.formatDateTime(now, "ddd, MMM d")
        }
    }
    

    // Instantiate the engine from ../lib/ThemeEngine.qml  
    Lib.ThemeEngine {
        id: theme
    }

    // -----------------------------------------------
    // COLOURS
    // -----------------------------------------------
    
    QtObject {
        id: pal
        // Surfaces + text from ThemeEngine (auto-switch with dark/light).
        // Accent colours use their own taskbarAccent config key so the taskbar
        // can have a different colour from the hub.
        property color bg:            Qt.rgba(theme.bgCard.r, theme.bgCard.g, theme.bgCard.b, 0.78)
        property color workspaces:    Qt.rgba(theme.bgCard.r, theme.bgCard.g, theme.bgCard.b, 0.92)
        property color textPrimary:   String(theme.textPrimary)
        property color textSecondary: String(theme.textSecondary)
        property color textAlternate: taskbar.isDarkMode ? "#2b3033" : '#2b3033'
        property color accent:        String(theme.barAccent)
        property color activePill:    String(theme.barAccent)
        property color hoverSpotlight:String(theme.hoverSpotlight)
        property color border:        String(theme.outline)
        property color hoverPillG0:   Qt.rgba(theme.barAccent.r, theme.barAccent.g, theme.barAccent.b, 0.35)
        property color hoverPillG1:   Qt.rgba(theme.barAccent.r, theme.barAccent.g, theme.barAccent.b, 0.55)
        property color hoverPillG2:   Qt.rgba(theme.barAccent.r, theme.barAccent.g, theme.barAccent.b, 0.35)
    }

    // -----------------------------------------------
    // Shared Battery object
    // -----------------------------------------------

    QtObject {
    id: batteryState
    
    property int rawCap: Lib.Battery.percent
    property int cap: (rawCap === 0 && !Lib.Battery.discharging) ? 50 : rawCap
    property bool plugged: Lib.Battery.plugged
    property bool isCharging: plugged || Lib.Battery.charging

    property string battColor: {
        const dark = taskbar.isDarkMode
        if (isCharging) return pal.accent
        const crit = dark ? '#ff0004' : '#ff001e'
        const low  = dark ? "#e69875" : '#a55524'
        const mid  = dark ? "#dbbc7f" : "#7a5b00"
        if (cap <= 10) return crit
        if (cap <= 20) return low
        if (cap <= 30) return mid
        return pal.textPrimary
    }
    
    property string dynamicIcon: {
        if (isCharging) return "󰂄"
        if (cap >= 98) return "󰁹"
        if (cap >= 90) return "󰂂"; if (cap >= 80) return "󰂁"
        if (cap >= 70) return "󰂀"; if (cap >= 60) return "󰁿"
        if (cap >= 50) return "󰁾"; if (cap >= 40) return "󰁽"
        if (cap >= 30) return "󰁼"; if (cap >= 20) return "󰁻"
        return "󰁺"
    }
}

    
     // -----------------------------------------------
    // HYPRLAND WINDOW CACHE
   // -----------------------------------------------
    QtObject {
        id: hyCache
        property var wsMap: ({})
        property bool pending: false

        function rebuild() {
            const m = {}
            const list = Hyprland.toplevels?.values ?? []
            for (const tl of list) {
                const id = tl?.workspace?.id
                if (!id) continue
                if (!m[id]) m[id] = []
                m[id].push(tl)
            }
            wsMap = m
            taskbar.hasWindows = list.length > 0
            if (Lib.Configuration.taskbarForceDockMode) {
                taskbar.isDockMode = true
            } else if (Lib.Configuration.taskbarForceWorkspaceMode) {
                taskbar.isDockMode = false
            } else {
                taskbar.isDockMode = !taskbar.hasWindows
            }
        }

        function scheduleRebuild() {
            if (pending) return
            pending = true
            Qt.callLater(() => {
                pending = false
                rebuild()
            })
        }

        Component.onCompleted: rebuild()
    }

    Timer {
        interval: 1500
        running: true; repeat: false
        onTriggered: hyCache.rebuild()
    }

    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (!ev || !ev.name) return
            if (ev.name === "openwindow" || ev.name === "closewindow" ||
                ev.name === "movewindowv2" || ev.name === "urgent") {
                Hyprland.refreshToplevels()
                hyCache.scheduleRebuild()
            }
        }
    }

    Connections {
        target: Lib.Configuration
        function onTaskbarForceDockModeChanged() { hyCache.scheduleRebuild() }
        function onTaskbarForceWorkspaceModeChanged() { hyCache.scheduleRebuild() }
    }
    
    // -----------------------------------------------
    // POLLERS
    // ----------------------------------------------- 
    
    // Updates
    Lib.CommandPoll {
        id: updates
        interval: updateProc.running ? 999999999 : 1800000
        command: Lib.Shell.sh(`
            if [ -e /var/lib/pacman/db.lck ]; then
                cat /tmp/qs_updates_count 2>/dev/null || echo 0
                exit 0
            fi
            n=$(checkupdates 2>/dev/null | wc -l)
            echo "$n" | tee /tmp/qs_updates_count
        `)
        parse: function(o) { return String(o ?? "").trim() }
    }

    Timer {
        interval: 15000
        running: true; repeat: false
        onTriggered: { if (!updateProc.running) updates.update() }
    }
    
    // Battery
    QtObject {
        id: batLogic
        property bool f20: false
        property bool f10: false

        // Already low when the shell starts
        Component.onCompleted: check(Lib.Battery.percent, Lib.Battery.discharging)

        function check(cap, discharging) {
            if (!discharging) {
                f20 = false; f10 = false; return
            }
            if (cap === 0) return
            if (cap <= 10 && !f10) {
                Lib.Shell.det("notify-send -u critical 'Battery Critically Low' 'Please Plug in your Charger'")
                f10 = true; f20 = true
            } else if (cap <= 20 && cap > 10 && !f20) {
                Lib.Shell.det("notify-send 'Battery Low' 'Please Plug in your Charger'")
                f20 = true
            }
        }
    }
    
    Connections {
        target: Lib.Battery
        function onPercentChanged() { batLogic.check(Lib.Battery.percent, Lib.Battery.discharging) }
        function onStateChanged()   { batLogic.check(Lib.Battery.percent, Lib.Battery.discharging) }
    }

    // ----------------------------------------------- 
    // UTILITIES
    // ----------------------------------------------- 

    
    // ICONS
    function getIcon(cls) {
        var c = (cls || "").toLowerCase()
        if (c.includes("firefox") || c.includes("zen") || c.includes("librewolf")) return "󰈹"
        if (c.includes("chromium") || c.includes("chrome") || c.includes("thorium")) return ""
        if (c.includes("brave")) return ""
        if (c.includes("qutebrowser")) return "󰖟"
        if (c.includes("kitty")) return "󰄛"
        if (c.includes("alacritty") || c.includes("foot") || c.includes("terminal") || c.includes("ghostty") || c.includes("wezterm")) return ""
        if (c.includes("code") || c.includes("codium")) return ""
        if (c.includes("sublime")) return "󰅳"
        if (c.includes("neovide") || c.includes("nvim")) return ""
        if (c.includes("idea") || c.includes("jetbrains")) return ""
        if (c.includes("pycharm")) return ""
        if (c.includes("webstorm")) return ""
        if (c.includes("clion")) return ""
        if (c.includes("android")) return "󰀴"
        if (c.includes("kate") || c.includes("texteditor")) return "󰈔"
        if (c.includes("nautilus") || c.includes("org.gnome.nautilus") || c.includes("files")) return ""
        if (c.includes("thunar") || c.includes("dolphin") || c.includes("nemo")) return ""
        if (c.includes("discord") || c.includes("vesktop")) return "󰙯"
        if (c.includes("slack")) return "󰒱"
        if (c.includes("telegram")) return ""
        if (c.includes("signal")) return "󰭹"
        if (c.includes("element")) return "󰘨"
        if (c.includes("whatsapp")) return "󰖣"
        if (c.includes("spotify")) return ""
        if (c.includes("vlc")) return "󰕼"
        if (c.includes("mpv") || c.includes("haruna") || c.includes("strawberry") || c.includes("rhythmbox") || c.includes("totem")) return ""
        if (c.includes("gimp")) return ""
        if (c.includes("inkscape")) return "󰕙"
        if (c.includes("krita")) return ""
        if (c.includes("blender")) return "󰂫"
        if (c.includes("audacity")) return "󰎈"
        if (c.includes("obs")) return ""
        if (c.includes("kdenlive")) return "󰕧"
        if (c.includes("steam")) return ""
        if (c.includes("lutris")) return "󰺵"
        if (c.includes("heroic")) return "󰊖"
        if (c.includes("prismlauncher")) return "󰍳"
        if (c.includes("libreoffice-writer")) return "󰈬"
        if (c.includes("calc")) return "󰧷"
        if (c.includes("impress")) return "󰈧"
        if (c.includes("libreoffice")) return "󰈙"
        if (c.includes("evince")) return "󰈦"
        if (c.includes("thunderbird")) return ""
        if (c.includes("settings") || c.includes("missioncenter")) return ""
        if (c.includes("look")) return ""
        if (c.includes("systemmonitor")) return "󰄨"
        if (c.includes("pavucontrol")) return "󰕾"
        if (c.includes("calculator")) return "󰃬"
        if (c.includes("weather")) return ""
        if (c.includes("evercal")) return "󰃭"
        if (c.includes("playing")) return "󰎄"
        if (c.includes("photos") || c.includes("org.gnome.loupe") || c.includes("imv") || c.includes("feh") || c.includes("eog") || c.includes("gthumb") || c.includes("qimgv") || c.includes("viewnior")) return ""
        if (c.includes ("swappy")) return "󰫕"
        if (c.includes ("amberol")) return "󱖏"
        if (c.includes ("xdm")) return ""
        if (c.includes ("zathura")) return ""
        if (c.includes ("focuswriter")) return "󱞁"
        if (c.includes ("lollypop")) return "󰎆"
        if (c.includes ("onlyoffice")) return ""
        if (c.includes ("edge")) return ""
        if (c.includes ("android")) return ""
        if (c.includes ("teams")) return "󰊻"

        return ""
    }

    // Doesn't move with the bar
    Item {
        id: revealRoot
        anchors.fill: parent

        HoverHandler {
            id: barHover
            onHoveredChanged: {
                if (hovered) { hideDelay.stop(); taskbar.hoverHeld = true }
                else hideDelay.restart()
            }
        }

        Item {
            id: triggerStrip
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            // Window extends 14 px offscreen
            anchors.bottomMargin: -taskbar.margins.bottom
            height: 3
        }
    }

    Timer {
        id: hideDelay
        interval: 450
        onTriggered: taskbar.hoverHeld = false
    }

    // -----------------------------------------------
    // MAIN CONTAINER
    // -----------------------------------------------
    Item {
        id: container
        parent: revealRoot
        transform: Translate { y: taskbar.hiddenPx }
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 10
        
        width: taskbar.isDockMode ? (parent.width - 20) : (parent.width - 20)
        height: 56
        
        Behavior on width {
            Lib.SpringSmooth { epsilon: 0.25 }
        }
        
        // ----------------------------------------------- 
        // BACKGROUND PILL
        // ----------------------------------------------- 
        Item {
            id: pillWrapper
            height: 58
            width: parent.width
            clip: true
            
            Rectangle {
                id: pill
                anchors.fill: parent
                anchors.bottomMargin: -12
                radius: 9
                color: taskbar.isDarkMode ? '#00ff0000' : '#00949689'
            }
            
            MouseArea {
                anchors.fill: parent
                propagateComposedEvents: true
                onPressed: mouse.accepted = false
            }

// ============================================================================================================================================================================================================================================================================================================================
            // ----------------------------------------------- 
            // DOCK MODE LAYOUT
            // ----------------------------------------------- 
            RowLayout {
                id: dockContent
                visible: taskbar.isDockMode
                opacity: taskbar.isDockMode ? 1.0 : 0.0
                anchors.centerIn: parent
                anchors.verticalCenterOffset: 4
                spacing: -5

                onXChanged: taskbar.scheduleHitRects()
                onWidthChanged: taskbar.scheduleHitRects()

                Behavior on opacity {
                    NumberAnimation { duration: 300; easing.type: Easing.OutQuart }
                }
                
                // Launcher
                Item {
                    Layout.preferredWidth: 48
                    Layout.preferredHeight: 48

                    onXChanged: taskbar.scheduleHitRects()
                    onYChanged: taskbar.scheduleHitRects()

                    DockButton {
                        id: dockLauncher
                        anchors.centerIn: parent
                        iconPath: "../lib/arch.svg"
                        tooltipText: "Applications"
                        onClicked: taskbar.emitLauncherClick()
                    }
                }
                
                Rectangle { 
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 32
                    color: taskbar.isDarkMode ? "#25FFFFFF" : "#25000000"
                }
//--------------------------------------------------------------------------------------------------------------------------------------------
                
                // Pinned Apps  /* change this if you want different apps*/
                Row {
                    spacing: -10
                    Layout.leftMargin: 4
                    Layout.rightMargin: 4
                    Layout.topMargin:0
                    
                    DockAppIcon {
                        iconName: "firefox"
                        appName: "Firefox"
                        onClicked: Lib.Shell.det("firefox")
                    }
                    
                    DockAppIcon {
                        iconName: "vscode"
                        appName: "VS Code"
                        onClicked: Lib.Shell.det("code")
                    }
                    
                    DockAppIcon {
                        iconName: "spotify"
                        appName: "Spotify"
                        onClicked: Lib.Shell.det("spotify")
                    }
                    
                    DockAppIcon {
                        iconName: "kitty"
                        appName: "Terminal"
                        onClicked: Lib.Shell.det("kitty")
                    }
                }
//-------------------------------------------------------------------------------------------------------------------------------------------
                // uncomment if you want a separator between icons and clock
                /*
                // Separator 
                Rectangle {
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 32
                    color: taskbar.isDarkMode ? "#25FFFFFF" : "#25000000"
                }
                */
                
                // CLOCK SEGMENT (DOCK)
                Item {
                    id: clockContainer
                    Layout.preferredWidth: dockClockSegment.width
                    Layout.preferredHeight: 32
                    
                    // Visual feedback scaling
                    scale: dockClockSegment.containsMouse ? 1.05 : 1.0
                    Behavior on scale { Lib.SpringSnappy {} }

                    onXChanged: taskbar.scheduleHitRects()
                    onWidthChanged: taskbar.scheduleHitRects()

                    MouseArea {
                        id: dockClockSegment
                        width: dockTimeContent.width + 24 // + padding
                        height: parent.height
                        hoverEnabled: true
                        onClicked: taskbar.emitHubToggle()

                        Rectangle {
                            anchors.fill: parent
                            radius: 9
                            color: parent.containsMouse
                                ? (taskbar.isDarkMode ? "#18FFFFFF" : "#18000000")
                                : "transparent"

                            Column {
                                id: dockTimeContent
                                anchors.centerIn: parent
                                spacing: 0

                                Text {
                                    id: dockTimeText
                                    text: taskbar.clockTime
                                    font.pixelSize: 13
                                    font.bold: true
                                    color: pal.textPrimary
                                }
                                
                                /* date
                                Text {
                                    id: dockDateText
                                    text: Qt.formatDateTime(new Date(), "yyyy, MMM d")
                                    font.pixelSize: 9
                                    opacity: 0.7
                                    color: pal.textSecondary
                                }

                                */
                            }

                        }
                    }
                }   
            }

            // BATTERY (DOCK MODE) - anchored to right
            Item {
                visible: taskbar.isDockMode
                opacity: taskbar.isDockMode ? 1.0 : 0.0
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.rightMargin: 0
                anchors.verticalCenterOffset: 5
                width: dockBatteryArea.width
                height: 32
                
                
                Behavior on opacity {
                    NumberAnimation { duration: 300; easing.type: Easing.OutQuart }
                }
                
                MouseArea {
                    id: dockBatteryArea
                    width: dockBatteryContent.width + 14
                    height: parent.height
                    hoverEnabled: true
                    onClicked: taskbar.emitSurfaceToggle()
                    
                    Rectangle {
                        anchors.fill: parent
                        radius: 9
                        color: parent.containsMouse
                            ? (taskbar.isDarkMode ? "#18FFFFFF" : "#18000000")
                            : "transparent"
                        
                        Row {
                            id: dockBatteryContent
                            anchors.centerIn: parent
                            spacing: 4
                            
                            Text {
                                text: batteryState.dynamicIcon
                                font.family: theme.iconFont
                                font.pixelSize: 17
                                color: batteryState.battColor
                                //rotation: -90
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            
                            Text {
                                text: batteryState.cap + "%"
                                font.family: theme.textFont
                                font.pixelSize: 11
                                font.bold: true
                                color: batteryState.battColor
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            
                        }
                        
                        SequentialAnimation {
                            running: batteryState.cap <= 10 && !batteryState.isCharging
                            loops: Animation.Infinite
                            NumberAnimation { target: dockBatteryArea.parent; property: "opacity"; to: 0.3; duration: 500 }
                            NumberAnimation { target: dockBatteryArea.parent; property: "opacity"; to: 1.0; duration: 500 }
                        }
                    }
                }
            }
                                                         // Dock mode ends here
// ============================================================================================================================================================================================================================================================================================================================
            // ---------------------------------------------- 
            // WORKSPACE MODE LAYOUT                        
            // --------------------------------------------

            RowLayout {
                id: workspaceContent
                visible: !taskbar.isDockMode
                opacity: !taskbar.isDockMode ? 1.0 : 0.0
                anchors.fill: parent
                anchors.margins: 10
                anchors.leftMargin: 0   
                anchors.rightMargin: 0    
                anchors.topMargin: 14 
                spacing: 10
                
                Behavior on opacity {
                    NumberAnimation { duration: 300; easing.type: Easing.OutQuart }
                }
                
                // LEFT SIDE: Launcher + Workspaces
                RowLayout {
                    spacing: 8
                    
                    // Launcher
                    Item {
                        id: launchRoot
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        Layout.alignment: Qt.AlignVCenter

                        property real pressScale: 1.0
                        property real hoverScale: hoverLaunch.hovered ? 1.05 : 1.0
                        property real iconPressScale: 1.0
                        property real iconHoverScale: hoverLaunch.hovered ? 1.12 : 1.0
                        property real iconSpin: 0

                        onXChanged: taskbar.scheduleHitRects()
                        onYChanged: taskbar.scheduleHitRects()

                        Behavior on hoverScale { Lib.SpringSnappy {} }
                        Behavior on iconHoverScale { Lib.SpringSnappy {} }

                        scale: pressScale * hoverScale

                        // Play the press animation without a press, for drawer toggles
                        // that did not come from this button.
                        function pulse() {
                            launchPressAnim.stop()
                            launchReleaseAnim.stop()
                            launchPulseAnim.restart()
                        }

                        HoverHandler { id: hoverLaunch }

                        Rectangle {
                            anchors.fill: parent
                            radius: 9
                            color: taskbar.isDarkMode ? pal.bg : "transparent"
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 9
                            color: launchIcon.color
                            opacity: launchPress.pressed ? 0.18 : (hoverLaunch.hovered ? 0.08 : 0.0)
                            Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        }

                        Rectangle {
                            id: launchFlash
                            anchors.centerIn: parent
                            width: parent.width
                            height: parent.height
                            radius: 9
                            color: launchIcon.color
                            opacity: 0
                            scale: 0.35
                        }

                        Item {
                            id: launchIcon
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: launchPress.pressed ? 1 : (hoverLaunch.hovered ? -3 : 0)
                            width: 21; height: 21
                            property color color: {
                                if (hoverLaunch.hovered) return taskbar.isDarkMode ? "#89b4fa" : "#1e66f5"
                                return taskbar.isDarkMode ? "#89b4fa" : "#1e66f5"
                            }

                            Image { 
                                id: lImg
                                source: "../lib/arch.svg"
                                visible: false
                                layer.enabled: true
                                // 2x texture for the hover zoom
                                layer.smooth: true
                                layer.textureSize: Qt.size(width * 2, height * 2)
                                anchors.fill: parent
                                fillMode: Image.PreserveAspectFit
                                sourceSize: Qt.size(44, 44)
                            }
                            // colorization would dim the blue
                            Rectangle {
                                anchors.fill: parent
                                color: parent.color
                                layer.enabled: true
                                layer.effect: MultiEffect { maskEnabled: true; maskSource: lImg; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                            }
                            scale: launchRoot.iconPressScale * launchRoot.iconHoverScale
                            rotation: launchRoot.iconSpin

                            Behavior on anchors.verticalCenterOffset {
                                Lib.SpringSnappy { epsilon: 0.25 }
                            }
                        }

                        ParallelAnimation {
                            id: launchPressAnim
                            NumberAnimation { target: launchRoot; property: "pressScale"; to: 0.86; duration: 110; easing.type: Easing.OutCubic }
                            NumberAnimation { target: launchRoot; property: "iconPressScale"; to: 0.82; duration: 110; easing.type: Easing.OutCubic }
                        }

                        ParallelAnimation {
                            id: launchReleaseAnim
                            Lib.SpringSnappy { target: launchRoot; property: "pressScale"; to: 1.0 }
                            Lib.SpringBouncy { target: launchRoot; property: "iconPressScale"; to: 1.0 }
                        }

                        SequentialAnimation {
                            id: launchPulseAnim
                            ParallelAnimation {
                                NumberAnimation { target: launchRoot; property: "pressScale"; to: 0.86; duration: 110; easing.type: Easing.OutCubic }
                                NumberAnimation { target: launchRoot; property: "iconPressScale"; to: 0.82; duration: 110; easing.type: Easing.OutCubic }
                            }
                            PauseAnimation { duration: 70 }
                            ScriptAction { script: { launchBurstAnim.restart(); launchReleaseAnim.restart() } }
                        }

                        SequentialAnimation {
                            id: launchBurstAnim
                            PropertyAction { target: launchFlash; property: "scale"; value: 0.35 }
                            PropertyAction { target: launchFlash; property: "opacity"; value: 0.42 }
                            PropertyAction { target: launchRoot; property: "iconSpin"; value: -9 }
                            ParallelAnimation {
                                NumberAnimation { target: launchFlash; property: "scale"; to: 1.0; duration: 340; easing.type: Easing.OutQuad }
                                NumberAnimation { target: launchFlash; property: "opacity"; to: 0.0; duration: 400; easing.type: Easing.OutCubic }
                                Lib.SpringBouncy { target: launchRoot; property: "iconSpin"; to: 0 }
                            }
                        }

                        MouseArea {
                            id: launchPress
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton

                            // spring won't stop the other
                            onPressed: { launchPulseAnim.stop(); launchReleaseAnim.stop(); launchPressAnim.restart() }
                            onReleased: { launchPressAnim.stop(); launchReleaseAnim.restart() }
                            onCanceled: { launchPressAnim.stop(); launchReleaseAnim.restart() }

                            onClicked: (mouse) => {
                                if (mouse.button === Qt.LeftButton) {
                                     launchBurstAnim.restart()
                                     taskbar.emitLauncherClick()
                                }
                            }
                        }
                    }
                    
                    // Workspace 1 has its own button
                    Item {
                        id: dashRoot
                        Layout.preferredWidth: 30
                        Layout.preferredHeight: 30
                        Layout.alignment: Qt.AlignVCenter

                        property bool isActive: taskbar.activeWsId === 1
                        property color gold: pal.activePill

                        scale: (dashPress.pressed ? 0.88 : 1.0) * (dashHover.hovered ? 1.05 : 1.0)
                        Behavior on scale { Lib.SpringSnappy {} }

                        HoverHandler { id: dashHover }

                        Rectangle {
                            anchors.fill: parent
                            radius: 9
                            color: dashRoot.isActive ? dashRoot.gold : (taskbar.isDarkMode ? pal.bg : "transparent")
                            Behavior on color { ColorAnimation { duration: 160 } }
                        }

                        Rectangle {
                            anchors.fill: parent
                            radius: 9
                            color: dashRoot.gold
                            opacity: dashRoot.isActive ? 0.0 : (dashPress.pressed ? 0.22 : (dashHover.hovered ? 0.12 : 0.0))
                            Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                        }

                        Item {
                            width: 23; height: 23
                            anchors.centerIn: parent
                            anchors.verticalCenterOffset: dashPress.pressed ? 1 : ((dashHover.hovered && !dashRoot.isActive) ? -2 : 0)
                            Behavior on anchors.verticalCenterOffset { Lib.SpringSnappy { epsilon: 0.25 } }

                            Image {
                                id: dashIcon
                                anchors.fill: parent
                                source: "../lib/dashboard_star.svg"
                                sourceSize: Qt.size(92, 92)
                                visible: false
                            }
                            MultiEffect {
                                anchors.fill: parent
                                source: dashIcon
                                colorization: 1.0
                                colorizationColor: dashRoot.isActive ? "#2b3033" : dashRoot.gold
                                Behavior on colorizationColor { ColorAnimation { duration: 160 } }
                                antialiasing: true
                            }
                        }

                        MouseArea {
                            id: dashPress
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: {
                                Lib.Shell.det("hyprctl dispatch 'hl.dsp.focus({ workspace = 1 })'")
                            }
                        }
                    }

                    // Workspaces, from 2 onwards
                    Rectangle {
                        id: wsContainer
                        Layout.preferredHeight: 29
                        Layout.preferredWidth: wsRow.width + 22
                        Layout.alignment: Qt.AlignVCenter
                        radius: 9
                        color: pal.workspaces
                        clip: true
                        
                        property int hoveredId: 0
                        property var hoveredItem: (hoveredId > 0) ? wsRepeater.itemAt(hoveredId - 2) : null
                        property int pressedId: 0
                        property var pressedItem: (pressedId > 0) ? wsRepeater.itemAt(pressedId - 2) : null

                        Rectangle {
                            id: activePill
                            property int currentId: taskbar.activeWsId
                            property var targetItem: wsRepeater.itemAt(currentId - 2)
                            opacity: targetItem ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 120 } }
                            // pillReady suppresses animation on the initial position set at load
                            property bool pillReady: false
                            Component.onCompleted: Qt.callLater(function() { pillReady = true })
                            x: targetItem ? (wsRow.x + targetItem.x) : 0
                            width: targetItem ? targetItem.width : 0
                            height: 22
                            anchors.verticalCenter: parent.verticalCenter
                            radius: 9
                            color: pal.activePill
                            Behavior on x { enabled: activePill.pillReady; Lib.SpringSmooth { epsilon: 0.25 } }
                            Behavior on width { enabled: activePill.pillReady; Lib.SpringSmooth { epsilon: 0.25 } }
                        }

                        Item {
                            id: hoverPillLayer
                            anchors.fill: parent
                            visible: wsContainer.hoveredId > 0 && wsContainer.hoveredId !== taskbar.activeWsId
                            opacity: visible ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                            
                            Rectangle {
                                property var t: wsContainer.hoveredItem
                                x: t ? (wsRow.x + t.x) : 0
                                width: t ? t.width : 0
                                height: 25
                                anchors.verticalCenter: parent.verticalCenter
                                radius: 9
                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: pal.hoverPillG0 }
                                    GradientStop { position: 0.45; color: pal.hoverPillG1 }
                                    GradientStop { position: 1.0; color: pal.hoverPillG2 }
                                }
                                Behavior on x { Lib.SpringSnappy { epsilon: 0.25 } }
                                Behavior on width { Lib.SpringSnappy { epsilon: 0.25 } }
                            }
                        }

                        Item {
                            id: pressPillLayer
                            anchors.fill: parent
                            visible: wsContainer.pressedId > 0
                            opacity: visible ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }

                            Rectangle {
                                property var t: wsContainer.pressedItem
                                x: t ? (wsRow.x + t.x) : 0
                                width: t ? t.width : 0
                                height: 25
                                anchors.verticalCenter: parent.verticalCenter
                                radius: 9
                                color: Qt.rgba(pal.textPrimary.r, pal.textPrimary.g, pal.textPrimary.b, 1)
                                opacity: 0.10
                                Behavior on x { Lib.SpringSnappy { epsilon: 0.25 } }
                                Behavior on width { Lib.SpringSnappy { epsilon: 0.25 } }
                            }
                        }

                        Row {
                            id: wsRow
                            anchors.centerIn: parent
                            spacing: 2
                            
                            Repeater {
                                id: wsRepeater
                                model: 10
                                
                                Item {
                                    id: wsDelegate
                                    property int wsId: index + 2
                                    property bool isActive: taskbar.activeWsId === wsId
                                    property var wsWindows: hyCache.wsMap[wsId] ?? []
                                    property int winCount: wsWindows.length
                                    property bool hasWindows: winCount > 0
                                    property bool isUrgent: wsWindows.some(tl => tl.urgent)

                                    width: hasWindows ? (winCount * 22 + 12) : 26
                                    height: 34

                                    HoverHandler {
                                        id: wsHover
                                        onHoveredChanged: {
                                            if (hovered) wsContainer.hoveredId = wsId
                                            else if (wsContainer.hoveredId === wsId) wsContainer.hoveredId = 0
                                        }
                                    }

                                    y: wsPress.pressed ? 1 : ((!isActive && wsHover.hovered) ? -2 : 0)
                                    scale: (wsPress.pressed ? 0.96 : 1.0) * ((!isActive && wsHover.hovered) ? 1.10 : 1.0)
                                    Behavior on y { Lib.SpringSnappy { epsilon: 0.25 } }
                                    Behavior on scale { Lib.SpringSnappy {} }

                                    Text {
                                        anchors.centerIn: parent
                                        visible: !wsDelegate.hasWindows
                                        text: "•"
                                        font.family: theme.iconFont
                                        font.pixelSize: 14
                                        lineHeight: 0.8
                                        verticalAlignment: Text.AlignVCenter
                                        Behavior on color { ColorAnimation { duration: 140 } }
                                        color: isActive ? "#2d353b" : (wsHover.hovered ? (taskbar.isDarkMode ? "#f2f2f2" : "#2d353b") : (taskbar.isDarkMode ? "#d5c9b2" : "#5c6a72"))
                                    }

                                    Row {
                                        anchors.centerIn: parent
                                        spacing: 0
                                        visible: wsDelegate.hasWindows
                                        
                                        Repeater {
                                            model: wsDelegate.wsWindows
                                            
                                            Item {
                                                width: 22
                                                height: 22

                                                property string safeClass: {
                                                    const o = modelData?.lastIpcObject
                                                    var c = o?.class ?? ""
                                                    if (!c) c = o?.initialClass ?? ""
                                                    if (!c) c = o?.initialTitle ?? ""
                                                    if (!c) c = modelData?.title ?? ""
                                                    return String(c)
                                                }

                                                QtObject {
                                                    id: flashColor
                                                    property color val: taskbar.isDarkMode ? "#d5c9b2" : "#1e2326"
                                                    SequentialAnimation on val {
                                                        running: modelData.urgent
                                                        loops: Animation.Infinite
                                                        ColorAnimation { to: "#e67e80"; duration: 200 }
                                                        ColorAnimation { to: "#dbbc7f"; duration: 200 }
                                                    }
                                                }
                                                
                                                Text {
                                                    anchors.centerIn: parent
                                                    text: taskbar.getIcon(parent.safeClass)
                                                    font.family: theme.iconFont
                                                    font.pixelSize: 18
                                                    lineHeight: 0.8
                                                    verticalAlignment: Text.AlignVCenter
                                                    font.hintingPreference: Font.PreferNoHinting
                                                    layer.enabled: true
                                                    layer.smooth: true
                                                    layer.mipmap: true
                                                    layer.textureSize: Qt.size(Math.ceil(width) * 2, Math.ceil(height) * 2)
                                                    Behavior on color { enabled: !modelData.urgent; ColorAnimation { duration: 140 } }
                                                    scale: (wsDelegate.isActive && wsHover.hovered) ? 1.25 : 1.0
                                                    Behavior on scale { Lib.SpringSnappy {} }
                                                    color: wsDelegate.isActive ? '#2b3033' :
                                                           (modelData.urgent ? flashColor.val :
                                                           (wsHover.hovered ? (taskbar.isDarkMode ? "#f2f2f2" : "#2d353b") :
                                                           (taskbar.isDarkMode ? "#d5c9b2" : "#1e2326")))
                                                }
                                            }
                                        }
                                    }
                                    
                                    MouseArea {
                                        id: wsPress
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        onPressed: wsContainer.pressedId = wsId
                                        onReleased: if (wsContainer.pressedId === wsId) wsContainer.pressedId = 0
                                        onCanceled: if (wsContainer.pressedId === wsId) wsContainer.pressedId = 0
                                        onClicked: Lib.Shell.det("hyprctl dispatch 'hl.dsp.focus({ workspace = " + wsId + " })'")
                                    }
                                }
                            }
                        }
                    }
                }

                //FILLER
                Item { Layout.fillWidth: true }
                

                // RIGHT SIDE: App Name + Status
                RowLayout {
                    spacing: 10
                    
                    // App/Media Name 
                    Item {
                        Layout.preferredWidth: 300 // Constrain width so it doesn't push others off
                        Layout.preferredHeight: 36
                        Layout.alignment: Qt.AlignRight
                        clip: true 
                        
                        property var player: Mpris.players.values[0] ?? null
                        property bool isPlaying: player && player.playbackState === MprisPlaybackState.Playing
                        property string trackTitle: player ? player.trackTitle : ""
                        property string trackArtist: player ? player.trackArtist : ""

                        Text {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !parent.isPlaying
                            text: Hyprland.activeToplevel?.title ?? "Desktop"
                            font.family: theme.textFont
                            font.weight: 600
                            font.pixelSize: 12
                            color: pal.textPrimary
                            width: Math.min(implicitWidth, parent.width)
                            horizontalAlignment: Text.AlignRight
                            elide: Text.ElideLeft 
                        }

                        RowLayout {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: parent.isPlaying
                            spacing: 8
                            
                            Text { 
                                text: ""
                                font.family: theme.iconFont
                                font.pixelSize: 13
                                color: pal.accent
                            }
                            
                            Text {
                                text: parent.parent.trackTitle + " <font color='" + pal.textSecondary + "'>- " + parent.parent.trackArtist + "</font>"
                                textFormat: Text.StyledText
                                font.family: theme.textFont
                                font.weight: 600
                                font.pixelSize: 12
                                color: pal.textPrimary
                                Layout.maximumWidth: 280
                                elide: Text.ElideRight
                            }
                        }
                    }

                    // Updates
                    TaskbarItem {
                        property color updatesBg: taskbar.isDarkMode ? pal.accent : '#be7f9b58'
                        property color updatesFg: taskbar.isDarkMode ? "#2d353b" : "#1e2326"

                        visible: updateProc.running || (updates.value !== "0" && updates.value !== "")
                        iconSource: "../lib/pacman.svg"
                        text: updateProc.running ? "…" : updates.value
                        bgColor: updatesBg
                        textColor: updatesFg
                        iconColor: updatesFg

                        Process {
                            id: updateProc
                            running: false
                            command: ["kitty", "-e", "bash", "-lc", "sudo pacman -Syu"]
                            onRunningChanged: { if (!running) updates.update() }
                        }

                        onClicked: updateProc.running = true
                    }
                    
                    // System Tray
                    Rectangle {
                        visible: SystemTray.items.values.length > 0
                        height: 24
                        Layout.preferredWidth: trayRow.implicitWidth + 10
                        radius: 9
                        color: pal.bg
                        border.width: 1
                        border.color: pal.border

                        Row {
                            id: trayRow
                            anchors.centerIn: parent
                            spacing: 6
                            
                            Repeater {
                                model: SystemTray.items
                                
                                Item {
                                    id: trayDelegate
                                    width: 16
                                    height: 16
                                    scale: trayPress.pressed ? 0.94 : (trayPress.containsMouse ? 1.06 : 1.0)
                                    Behavior on scale { Lib.SpringSnappy {} }

                                    Rectangle {
                                        anchors.fill: parent
                                        radius: width / 2
                                        color: pal.hoverSpotlight
                                        opacity: trayPress.pressed ? 1.0 : (trayPress.containsMouse ? 0.8 : 0.0)
                                        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                                    }

                                    Image {
                                        id: trayImg
                                        anchors.centerIn: parent
                                        width: 14
                                        height: 14
                                        source: modelData.icon
                                        sourceSize: Qt.size(28, 28)
                                        fillMode: Image.PreserveAspectFit
                                        visible: false
                                        layer.enabled: true
                                        layer.smooth: true
                                        layer.textureSize: Qt.size(width * 2, height * 2)
                                    }
                                    // tray icons vary in colour
                                    Rectangle {
                                        anchors.fill: trayImg
                                        color: trayPress.containsMouse ? pal.accent : pal.textPrimary
                                        Behavior on color { ColorAnimation { duration: 150 } }
                                        layer.enabled: true
                                        layer.effect: MultiEffect { maskEnabled: true; maskSource: trayImg; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0 }
                                    }

                                    readonly property string tipText: modelData.tooltipTitle || modelData.title || modelData.id || ""
                                    property bool tipShown: false
                                    Timer {
                                        interval: 400
                                        running: trayPress.containsMouse && !trayPress.pressed
                                        onTriggered: trayDelegate.tipShown = true
                                    }
                                    Connections {
                                        target: trayPress
                                        function onContainsMouseChanged() { if (!trayPress.containsMouse) trayDelegate.tipShown = false }
                                        function onPressedChanged() { if (trayPress.pressed) trayDelegate.tipShown = false }
                                    }
                                    Rectangle {
                                        visible: opacity > 0.01
                                        anchors.horizontalCenter: parent.horizontalCenter
                                        anchors.top: parent.bottom
                                        anchors.topMargin: 12
                                        width: tipLabel.implicitWidth + 16
                                        height: 24
                                        radius: 6
                                        color: taskbar.isDarkMode ? "#F01a1a1a" : "#F0f5f5f5"
                                        opacity: trayDelegate.tipShown && trayDelegate.tipText !== "" ? 1.0 : 0.0
                                        scale: opacity > 0.5 ? 1.0 : 0.9
                                        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutQuart } }
                                        Behavior on scale { Lib.SpringSnappy {} }
                                        Text {
                                            id: tipLabel
                                            anchors.centerIn: parent
                                            text: trayDelegate.tipText
                                            textFormat: Text.PlainText
                                            color: pal.textPrimary
                                            font.pixelSize: 11
                                            font.weight: Font.Medium
                                        }
                                    }

                                    MouseArea {
                                        id: trayPress
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                                        onClicked: (mouse) => {
                                            if (mouse.button === Qt.LeftButton && !modelData.onlyMenu)
                                                modelData.activate()
                                            else if (mouse.button === Qt.MiddleButton)
                                                modelData.secondaryActivate()
                                            else if (modelData.hasMenu) {
                                                var p = trayDelegate.mapToItem(null, 0, trayDelegate.height + 4)
                                                modelData.display(taskbar, p.x, p.y)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    
                    // Battery
                    TaskbarItem {
                    id: wsBattery
                    Layout.preferredWidth: 60
                    onClicked: taskbar.emitSurfaceToggle()
                    onXChanged: taskbar.scheduleHitRects()
                    onWidthChanged: taskbar.scheduleHitRects()

                    icon: batteryState.dynamicIcon
                    text: batteryState.cap + "%"
                    bgColor: pal.bg
                    iconColor: batteryState.battColor
                    textColor: batteryState.battColor

                    SequentialAnimation {
                        running: batteryState.cap <= 10 && !batteryState.isCharging
                        loops: Animation.Infinite
                        NumberAnimation { target: parent; property: "opacity"; to: 0.3; duration: 500 }
                        NumberAnimation { target: parent; property: "opacity"; to: 1.0; duration: 500 }
                    }
                }
                    
                    // Clock
                    Item {
                        id: wsClockItem
                        Layout.preferredHeight: 28
                        Layout.preferredWidth: clockRow.implicitWidth + 24

                        onXChanged: taskbar.scheduleHitRects()
                        onWidthChanged: taskbar.scheduleHitRects()
                        // pillWrapper clips, and the row sits flush against its right
                        // edge, so the hover scale needs room or it loses its corner
                        Layout.rightMargin: 6
                        
                        // Effects
                        scale: clockArea.pressed ? 0.82 : (clockHover.hovered ? 1.03 : 1.0)
                        Behavior on scale { Lib.SpringSnappy {} }

                        // Background
                        Rectangle {
                            id: clockBg
                            anchors.fill: parent
                            radius: 9
                            color: pal.bg
                            
                            Rectangle {
                                anchors.fill: parent
                                radius: 9
                                color: pal.hoverSpotlight
                                opacity: clockHover.hovered ? 1.0 : 0.0
                                Behavior on opacity { NumberAnimation { duration: 150 } }
                            }
                        }

                        

                        // Content
                        RowLayout {
                            id: clockRow
                            anchors.centerIn: parent
                            spacing: 6
                            
                            Text {
                                id: dateText
                                text: taskbar.clockDate
                                font.family: theme.textFont
                                font.pixelSize: 11
                                font.weight: 800
                                color: pal.accent
                            }

                            Text {
                                text: "•"
                                font.pixelSize: 8
                                color: pal.textSecondary
                            }

                            Text {
                                id: timeText
                                text: taskbar.clockTime
                                font.family: theme.textFont
                                font.pixelSize: 11
                                font.weight: 800
                                color: pal.textPrimary
                            }
                        }
                        
                        MouseArea {
                            id: clockArea
                            anchors.fill: parent
                            hoverEnabled: true
                            onPressed: (mouse) => { taskbar.emitHubToggle(); mouse.accepted = true }
                        }
                        
                        HoverHandler {
                            id: clockHover
                        }
                    }
                }
            }
        }
    }
// ============================================================================================================================================================================================================================================================================================================================
    // --------------------------------------------
    // COMPONENTS
    // -------------------------------------------
    
    component DockButton: MouseArea {
        id: btn
        property string iconPath: ""
        property string tooltipText: ""
        property real pressScale: 1.0
        property real hoverScale: btn.containsMouse ? 1.08 : 1.0
        property real iconPressScale: 1.0
        property real iconSpin: 0

        width: 33
        height: 32
        hoverEnabled: true

        Behavior on hoverScale {
            Lib.SpringSnappy {}
        }

        // Play the press animation without a press, for drawer toggles that did
        // not come from this button.
        function pulse() {
            dockPressAnim.stop()
            dockReleaseAnim.stop()
            dockPulseAnim.restart()
        }

        // spring won't stop the other
        onPressed: { dockPulseAnim.stop(); dockReleaseAnim.stop(); dockPressAnim.restart() }
        onCanceled: { dockPressAnim.stop(); dockReleaseAnim.restart() }
        onReleased: {
            dockPressAnim.stop()
            dockReleaseAnim.restart()
            if (btn.containsMouse) dockBurstAnim.restart()
        }

        Rectangle {
            id: btnBg
            anchors.fill: parent
            radius: 8
            color: parent.containsMouse ? (taskbar.isDarkMode ? "#18FFFFFF" : "#18000000") : "transparent"

            Behavior on color {
                ColorAnimation { duration: 200; easing.type: Easing.OutQuart }
            }

            scale: btn.pressScale * btn.hoverScale

            Rectangle {
                id: dockFlash
                anchors.centerIn: parent
                width: parent.width
                height: parent.height
                radius: 8
                color: taskbar.isDarkMode ? "#ffffff" : "#000000"
                opacity: 0
                scale: 0.35
            }

            // Icon and overlay
            Item {
                id: dockIconWrap
                anchors.centerIn: parent
                width: 24
                height: 24
                scale: btn.iconPressScale
                rotation: btn.iconSpin

                Image {
                    id: launcherIcon
                    anchors.fill: parent
                    source: btn.iconPath
                    sourceSize: Qt.size(128, 128)
                    smooth: true
                    antialiasing: true
                    mipmap: true
                    visible: taskbar.isDarkMode
                }

                MultiEffect {
                    anchors.fill: launcherIcon
                    source: launcherIcon
                    colorization: 0x5b / 255
                    colorizationColor: "black"
                    visible: !taskbar.isDarkMode
                }
            }
        }

        ParallelAnimation {
            id: dockPressAnim
            NumberAnimation { target: btn; property: "pressScale"; to: 0.88; duration: 110; easing.type: Easing.OutCubic }
            NumberAnimation { target: btn; property: "iconPressScale"; to: 0.84; duration: 110; easing.type: Easing.OutCubic }
        }

        ParallelAnimation {
            id: dockReleaseAnim
            Lib.SpringSnappy { target: btn; property: "pressScale"; to: 1.0 }
            Lib.SpringBouncy { target: btn; property: "iconPressScale"; to: 1.0 }
        }

        SequentialAnimation {
            id: dockPulseAnim
            ParallelAnimation {
                NumberAnimation { target: btn; property: "pressScale"; to: 0.88; duration: 110; easing.type: Easing.OutCubic }
                NumberAnimation { target: btn; property: "iconPressScale"; to: 0.84; duration: 110; easing.type: Easing.OutCubic }
            }
            PauseAnimation { duration: 70 }
            ScriptAction { script: { dockBurstAnim.restart(); dockReleaseAnim.restart() } }
        }

        SequentialAnimation {
            id: dockBurstAnim
            PropertyAction { target: dockFlash; property: "scale"; value: 0.35 }
            PropertyAction { target: dockFlash; property: "opacity"; value: 0.30 }
            PropertyAction { target: btn; property: "iconSpin"; value: -9 }
            ParallelAnimation {
                NumberAnimation { target: dockFlash; property: "scale"; to: 1.0; duration: 340; easing.type: Easing.OutQuad }
                NumberAnimation { target: dockFlash; property: "opacity"; to: 0.0; duration: 400; easing.type: Easing.OutCubic }
                Lib.SpringBouncy { target: btn; property: "iconSpin"; to: 0 }
            }
        }


        Rectangle {
            id: tooltip
            visible: parent.containsMouse && tooltipText !== ""
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.bottom
            anchors.topMargin: 8
            
            width: tooltipLabel.implicitWidth + 16
            height: 24
            radius: 6
            color: taskbar.isDarkMode ? "#F01a1a1a" : "#F0f5f5f5"
            
            opacity: parent.containsMouse ? 1.0 : 0.0
            scale: parent.containsMouse ? 1.0 : 0.9
            
            Behavior on opacity {
                NumberAnimation { duration: 150; easing.type: Easing.OutQuart }
            }
            
            Behavior on scale {
                Lib.SpringSnappy {}
            }

            transform: Translate {
                y: parent.containsMouse ? 0 : -4
                Behavior on y {
                    Lib.SpringSnappy { epsilon: 0.25 }
                }
            }
            
            Text {
                id: tooltipLabel
                anchors.centerIn: parent
                text: btn.tooltipText
                color: pal.textPrimary
                font.pixelSize: 9
                font.weight: Font.Medium
            }
        }
    }
    
    component DockAppIcon: Item {
    id: appIcon
    property string iconName: ""
    property string appName: ""
    property bool isActive: false
    
    width: 46
    height: 46
    
    HoverHandler { id: iconHover }
    scale: iconPress.pressed ? 0.85 : (iconHover.hovered ? 1.13 : 1.0)
    y: iconPress.pressed ? 2 : (iconHover.hovered ? -5 : 0)
    
    Behavior on scale {
        Lib.SpringSnappy {}
    }

    Behavior on y {
        Lib.SpringSnappy { epsilon: 0.25 }
    }
    
    Rectangle {
        id: iconBg
        width: 29  
        height: 29
        anchors.centerIn: parent
        radius: 6 
        color: iconHover.hovered ? (taskbar.isDarkMode ? "transparent" : "transparent") : "transparent"
        
        Behavior on color {
            ColorAnimation { duration: 180; 
            easing.type: Easing.OutQuart }
        }
        
        Image {
            id: appIconImg
            anchors.centerIn: parent
            width: 24
            height: 24
            source: "image://icon/" + appIcon.iconName
            sourceSize: Qt.size(128, 128)
            smooth: true
            antialiasing: true
            mipmap: true
            cache: true
            visible: taskbar.isDarkMode
        }

        MultiEffect {
            anchors.fill: appIconImg
            source: appIconImg
            colorization: 0x25 / 255
            colorizationColor: "black"
            visible: !taskbar.isDarkMode
        }
        
    }
    
    MouseArea {
        id: iconPress
        anchors.fill: parent
        hoverEnabled: true
        onClicked: appIcon.clicked()
    }
    
    signal clicked()
    
    Rectangle {
        visible: iconHover.hovered && appName !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.bottom
        anchors.topMargin: 12
        
        width: appNameLabel.implicitWidth + 16
        height: 24
        radius: 8
        color: taskbar.isDarkMode ? "#F01a1a1a" : "#F0f5f5f5"
        
        opacity: iconHover.hovered ? 1.0 : 0.0
        scale: iconHover.hovered ? 1.0 : 0.85
        
        Behavior on opacity {
            NumberAnimation { duration: 180; easing.type: Easing.OutQuart }
        }
        
        Behavior on scale {
            Lib.SpringSnappy {}
        }

        transform: Translate {
            y: iconHover.hovered ? 0 : -6
            Behavior on y {
                Lib.SpringSnappy { epsilon: 0.25 }
            }
        }
        
        Text {
            id: appNameLabel
            anchors.centerIn: parent
            text: appIcon.appName
            color: pal.textPrimary
            font.pixelSize: 9
            font.weight: Font.Medium
        }
    }
}
    
    component TaskbarItem: Rectangle {
        id: root
        property string icon: ""
        property string text: ""
        property string iconSource: ""
        property color textColor: "#d5c9b2"
        property color iconColor: root.textColor
        property color bgColor: Qt.rgba(0.23, 0.25, 0.22, 0.25)
        
        signal clicked(var mouse)

        height: 28
        implicitWidth: layout.implicitWidth + 20
        radius: 9
        color: bgColor
        
        HoverHandler { id: hover }
        
        scale: press.pressed ? 0.94 : (hover.hovered ? 1.06 : 1.0)
        Behavior on scale { Lib.SpringSnappy {} }

        RowLayout {
            id: layout
            anchors.centerIn: parent
            spacing: 6
            
            Text {
                visible: root.icon !== ""
                text: root.icon
                font.family: theme.iconFont
                font.pixelSize: 12
                color: root.iconColor
            }
            
            Item {
                visible: root.iconSource !== ""
                Layout.alignment: Qt.AlignVCenter
                width: 14
                height: 14
                
                Image {
                    id: iSrc
                    anchors.fill: parent
                    source: root.iconSource
                    sourceSize: Qt.size(28, 28)
                    visible: false
                }

                MultiEffect {
                    anchors.fill: parent
                    source: iSrc
                    brightness: 1.0
                    colorization: 1.0
                    colorizationColor: root.iconColor
                    antialiasing: true
                }
            }
            
            Text {
                visible: root.text !== ""
                text: root.text
                font.family: theme.textFont
                font.pixelSize: 11
                font.weight: 700
                color: root.textColor
            }
        }
        
        MouseArea {
            id: press
            anchors.fill: parent
            hoverEnabled: true
            onClicked: (mouse) => root.clicked(mouse)
        }
    }
}