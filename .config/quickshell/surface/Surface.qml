import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "../lib" as Lib

// Fans, cpu, turbo, power limit and swap, applied through pkexec surface-ctl.
PanelWindow {
    id: win
    color: "transparent"
    visible: false
    anchors { top: true; bottom: true; left: true; right: true }

    // Matches the hub's clearance
    margins {
        top: 2
        bottom: Lib.Configuration.barStyle !== "top" && Lib.Configuration.taskbarAutoHide
            ? Lib.Configuration.taskbarExclusiveZone - 14 : 0
    }
    aboveWindows: true
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "snes-surface"
    // Polkit dialog opens below this
    focusable: visible && !authPending
    WlrLayershell.keyboardFocus: visible && !authPending ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    // Hole for the toggle button
    property rect toggleHole: Qt.rect(0, 0, 0, 0)
    Region {
        id: fullMask
        width: win.width
        height: win.height
        Region {
            intersection: Intersection.Subtract
            x: win.toggleHole.x
            y: win.toggleHole.y - 2
            width: win.toggleHole.width
            height: win.toggleHole.height
        }
    }
    Region { id: cardMask; item: card }
    mask: authPending ? cardMask : fullMask

    // ---- Opening and closing ----

    property real shown: 0
    readonly property bool closing: closeAnim.running

    NumberAnimation {
        id: openAnim
        target: win; property: "shown"; to: 1
        duration: 220; easing.type: Easing.OutCubic
    }
    NumberAnimation {
        id: closeAnim
        target: win; property: "shown"; to: 0
        duration: 200; easing.type: Easing.OutCubic
        onFinished: win.visible = false
    }
    readonly property bool animating: openAnim.running || closeAnim.running

    function open() {
        closeAnim.stop()
        visible = true
        openAnim.start()
    }
    // Hidden even if never shown
    function close() {
        if (!visible) return
        openAnim.stop()
        closeAnim.start()
    }
    function toggle() { visible && !closing ? close() : open() }

    onVisibleChanged: {
        Lib.Shell.nudgeCursor()
        if (visible) {
            refresh()
            note = ""
            keyNav = false
            cursorRow = 0
            root.forceActiveFocus()
        }
    }

    // ---- State ----

    Lib.ThemeEngine { id: theme }
    readonly property color surfaceCol: Lib.PopupStyle.surface(theme)
    // StyledText mangles alpha colours
    readonly property color ink: Lib.PopupStyle.solid(theme, theme.textPrimary)
    readonly property color dim: Lib.PopupStyle.solid(theme, theme.textSecondary)
    readonly property color sel: Lib.PopupStyle.solid(theme, theme.accent)
    readonly property color danger: Lib.PopupStyle.solid(theme, theme.accentRed)

    readonly property var rows: [
        { key: "fans",  label: "Fans",      opts: [["cool", "Cool"], ["quiet", "Quiet"], ["balanced", "Balanced"], ["performance", "Performance"]] },
        { key: "cpu",   label: "Processor", opts: [["auto", "Auto"], ["powersave", "Saver"], ["performance", "Performance"]] },
        { key: "turbo", label: "Turbo",     opts: [["auto", "Auto"], ["on", "On"], ["off", "Off"]] },
        { key: "power", label: "Power",     opts: [["low", "Low"], ["full", "Full"]] },
        { key: "swap",  label: "Swap",      opts: [["on", "On"], ["off", "Off"]] }
    ]

    property var st: ({})
    readonly property bool onBattery: st.status === "Discharging"
    readonly property int temp: parseInt(st.temp) || 0

    readonly property string statePath: Qt.resolvedUrl("state.sh").toString().replace(/^file:\/\//, "")
    function refresh() { if (!stateProc.running) stateProc.running = true }

    Process {
        id: stateProc
        command: ["bash", win.statePath]
        stdout: StdioCollector {
            onStreamFinished: {
                var next = {}
                String(text).split("\n").forEach(function (line) {
                    var i = line.indexOf("=")
                    if (i > 0) next[line.substring(0, i)] = line.substring(i + 1)
                })
                win.st = next
            }
        }
    }
    Timer {
        interval: 2000
        repeat: true
        // No redraws mid-fade
        running: win.visible && !win.closing && !win.authPending
        onTriggered: win.refresh()
    }

    // ---- Applying ----

    property bool authPending: false
    property string pendingKey: ""
    property string pendingVal: ""
    property string note: ""
    readonly property string installNote:
        "Changes need surface-ctl. Install it with: sudo install -m 755 utilities/surface-ctl /usr/local/bin/"
    onStChanged: if (st.ctl === "1" && note === installNote) note = ""

    // st.ctl may be stale
    function apply(key, val) {
        if (authPending || st[key] === val) return
        note = ""
        pendingKey = key
        pendingVal = val
        authPending = true
        applyProc.command = ["pkexec", "/usr/local/bin/surface-ctl", key, val]
        applyProc.running = true
    }

    Process {
        id: applyProc
        stderr: StdioCollector { id: applyErr }
        onExited: (code) => {
            // 126: prompt dismissed
            var why = String(applyErr.text || "").trim().split("\n").pop()
            if (/No such file/.test(why)) {
                win.note = win.installNote
            } else if (code !== 0 && code !== 126) {
                var row = win.rows.filter(function (r) { return r.key === win.pendingKey })[0]
                win.note = (row ? row.label : win.pendingKey) + " didn't change" + (why ? ": " + why : ".")
            }
            win.authPending = false
            win.pendingKey = ""
            win.pendingVal = ""
            win.refresh()
            root.forceActiveFocus()
        }
    }

    // ---- Keyboard ----

    // Hidden until an arrow press
    property bool keyNav: false
    property int cursorRow: 0
    property int cursorOpt: 0
    function optIndex(r, val) {
        var o = rows[r].opts
        for (var i = 0; i < o.length; i++) if (o[i][0] === val) return i
        return 0
    }

    Item {
        id: root
        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: win.close()
        Keys.onPressed: (event) => {
            var n = win.rows.length
            var arrow = [Qt.Key_Up, Qt.Key_Down, Qt.Key_Left, Qt.Key_Right].indexOf(event.key) >= 0
            if (arrow && !win.keyNav) {
                win.keyNav = true
                win.cursorOpt = win.optIndex(win.cursorRow, win.st[win.rows[win.cursorRow].key])
                event.accepted = true
                return
            }
            if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) {
                win.cursorRow = (win.cursorRow + (event.key === Qt.Key_Down ? 1 : -1) + n) % n
                win.cursorOpt = win.optIndex(win.cursorRow, win.st[win.rows[win.cursorRow].key])
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
                var m = win.rows[win.cursorRow].opts.length
                win.cursorOpt = (win.cursorOpt + (event.key === Qt.Key_Right ? 1 : -1) + m) % m
            } else if (win.keyNav && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space)) {
                var row = win.rows[win.cursorRow]
                win.apply(row.key, row.opts[win.cursorOpt][0])
            } else return
            event.accepted = true
        }

        MouseArea {
            anchors.fill: parent
            onPressed: win.close()
        }

        // ---- Card ----

        Rectangle {
            id: shadowSrc
            anchors.fill: card
            radius: card.radius
            color: win.surfaceCol
            visible: false
        }
        MultiEffect {
            anchors.fill: card
            source: shadowSrc
            opacity: card.opacity
            transform: Translate { y: (1 - win.shown) * 20 }
            shadowEnabled: true
            shadowColor: Lib.PopupStyle.shadowColor(theme)
            shadowBlur: Lib.PopupStyle.shadowBlur
            blurMax: Lib.PopupStyle.shadowBlurMax
            shadowVerticalOffset: Lib.PopupStyle.shadowOffset
            autoPaddingEnabled: true
        }

        Rectangle {
            id: card
            width: 800
            height: content.implicitHeight + 49
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 10
            radius: 9
            color: win.surfaceCol
            border.width: Lib.PopupStyle.hairline(theme)
            border.color: theme.outline
            opacity: win.shown
            transform: Translate { y: (1 - win.shown) * 20 }
            // Single texture while fading
            layer.enabled: win.animating
            layer.smooth: true

            // Stops the backdrop closing
            MouseArea { anchors.fill: parent; onPressed: (m) => m.accepted = true }

            Column {
                id: content
                x: 27
                y: 27
                width: card.width - plate.width - 54

                Text {
                    text: (win.onBattery ? "On battery, "
                        : (parseInt(win.st.pct) >= parseInt(win.st.stop) ? "Plugged in, " : "Charging, "))
                        + (win.st.pct || "–") + "%"
                    font.family: "Newsreader"
                    font.pixelSize: 31
                    color: win.ink
                    renderType: Text.NativeRendering
                }

                Row {
                    x: -3
                    topPadding: 4
                    spacing: 7

                    Brace { text: "{" }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Stat { glyph: "battery"; html: win.timeLine() }
                        Row {
                            spacing: 22
                            Stat { glyph: "temp"; html: win.num(win.st.temp, win.temp >= 85) + win.num("°", win.temp >= 85) }
                            Stat { glyph: "fan"; html: win.num(Number(win.st.fan || 0).toLocaleString(Qt.locale("en_US"), "f", 0)) + "<i> rpm</i>" }
                            // Charger reports input, not draw
                            Stat { glyph: "power"; html: win.num((win.onBattery ? "" : "+") + (win.st.watts || "–")) + "<i> W</i>" }
                            Stat { glyph: "memory"; html: win.num(win.st.mem) + "<i> GB</i>" }
                        }
                    }
                    Brace { text: "}" }
                }

                Item { width: 1; height: 18 }

                Repeater {
                    model: win.rows
                    SettingRow { required property var modelData; required property int index; row: modelData; rowIndex: index }
                }

                Text {
                    visible: win.note !== ""
                    width: parent.width
                    topPadding: 10
                    text: win.note
                    wrapMode: Text.WordWrap
                    font.family: "Newsreader"
                    font.pixelSize: 17
                    color: win.danger
                    renderType: Text.NativeRendering
                }
            }

            Rectangle {
                anchors { top: parent.top; bottom: parent.bottom; right: plate.left }
                width: 1
                color: theme.outline
            }

            Item {
                id: plate
                anchors { top: parent.top; bottom: parent.bottom; right: parent.right }
                width: 280

                Column {
                    anchors.centerIn: parent
                    spacing: 26

                    // add a link to your laptop's image or any image you want to appear here
                    Logo { source: ""; width: 74; height: 21; tint: win.ink }
                    Item {
                        width: 236
                        height: machine.paintedHeight
                        Image {
                            id: machine
                            width: parent.width
                            // add a link to your laptop's image or any image you want to appear here
                            source: ""
                            fillMode: Image.PreserveAspectFit
                            mipmap: true
                            smooth: true
                        }
                        // Heat from 55° to 95°
                        Shape {
                            id: heat
                            x: parent.width * 0.18
                            y: parent.height * 0.22
                            width: parent.width * 0.64
                            height: parent.height * 0.42
                            opacity: Math.max(0, Math.min(1, (win.temp - 55) / 40)) * 0.7
                            Behavior on opacity { NumberAnimation { duration: 1200 } }
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeColor: "transparent"
                                fillGradient: RadialGradient {
                                    centerX: heat.width / 2; centerY: heat.height / 2
                                    focalX: heat.width / 2; focalY: heat.height / 2
                                    centerRadius: heat.width / 2
                                    GradientStop { position: 0; color: win.danger }
                                    GradientStop { position: 1; color: "transparent" }
                                }
                                startX: 0; startY: heat.height / 2
                                PathArc { x: heat.width; y: heat.height / 2; radiusX: heat.width / 2; radiusY: heat.height / 2 }
                                PathArc { x: 0; y: heat.height / 2; radiusX: heat.width / 2; radiusY: heat.height / 2 }
                            }
                        }
                    }
                    Logo { source: "assets/logo-arch.png"; width: 112; height: 38; tint: win.dim }
                }
            }
        }
    }

    // ---- Text helpers ----

    function num(v, hot) {
        return "<font color='" + (hot ? win.danger : win.ink) + "'>" + (v === undefined ? "–" : v) + "</font>"
    }
    function timeLine() {
        var h = parseFloat(st.hours)
        if (!onBattery && parseInt(st.pct) >= parseInt(st.stop)) return "<i>holding at </i>" + num(st.stop + "%")
        if (isNaN(h) || h < 0) return num("–")
        var hm = num(Math.floor(h)) + "<i> h </i>" + num(String(Math.round((h % 1) * 60)).padStart(2, "0")) + "<i> min</i>"
        return onBattery ? hm + "<i> left</i>" : "<i>to </i>" + num(st.stop + "%") + "<i> in </i>" + hm
    }

    // ---- Pieces ----

    component Brace: Text {
        font.family: "Newsreader"
        font.weight: Font.Light
        font.pixelSize: 50
        color: win.dim
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: -3
    }

    component Glyph: Item {
        property string name
        width: 13
        height: 13
        Image {
            id: gImg
            anchors.fill: parent
            source: "assets/g-" + parent.name + ".svg"
            sourceSize: Qt.size(26, 26)
            visible: false
        }
        MultiEffect {
            anchors.fill: parent
            source: gImg
            colorization: 1.0
            colorizationColor: win.dim
            brightness: 1.0
        }
    }

    component Stat: Row {
        property string glyph
        property string html
        spacing: 5
        Glyph { name: parent.glyph; anchors.verticalCenter: parent.verticalCenter }
        Text {
            text: parent.html
            textFormat: Text.StyledText
            font.family: "CMU Typewriter Text"
            font.pixelSize: 17
            color: win.dim
            renderType: Text.NativeRendering
        }
    }

    component Logo: Item {
        property alias source: lImg.source
        property color tint
        anchors.horizontalCenter: parent.horizontalCenter
        Image {
            id: lImg
            anchors.fill: parent
            fillMode: Image.PreserveAspectFit
            mipmap: true
            visible: false
        }
        MultiEffect {
            anchors.fill: parent
            source: lImg
            colorization: 1.0
            colorizationColor: parent.tint
            brightness: 1.0
        }
    }

    // Label left, choices right
    component SettingRow: Rectangle {
        id: sr
        property var row
        property int rowIndex
        readonly property bool isCursor: win.keyNav && win.cursorRow === rowIndex
        width: content.width + 16
        x: -8
        height: 38
        radius: 6
        color: isCursor || rowHover.hovered ? Qt.rgba(win.sel.r, win.sel.g, win.sel.b, 0.12) : "transparent"
        Behavior on color { ColorAnimation { duration: 100 } }
        HoverHandler { id: rowHover }

        Text {
            anchors { left: parent.left; leftMargin: 9; verticalCenter: parent.verticalCenter }
            text: sr.row.label
            font.family: "Newsreader"
            font.pixelSize: 22
            color: win.ink
            renderType: Text.NativeRendering
        }

        Row {
            anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
            spacing: 2
            Repeater {
                model: sr.row.opts
                Rectangle {
                    id: opt
                    required property var modelData
                    required property int index
                    readonly property string val: modelData[0]
                    readonly property bool on: win.st[sr.row.key] === val
                    readonly property bool warn: on && sr.row.key === "cpu" && val === "performance" && win.onBattery
                    readonly property bool pending: win.pendingKey === sr.row.key && win.pendingVal === val
                    readonly property bool cursor: sr.isCursor && win.cursorOpt === index
                    width: optText.implicitWidth + 18
                    height: 29
                    radius: 6
                    color: on ? (warn ? win.danger : win.sel)
                        : (optHover.hovered || cursor ? Qt.rgba(win.sel.r, win.sel.g, win.sel.b, 0.18) : "transparent")
                    border.width: pending ? 1 : 0
                    border.color: win.sel
                    Behavior on color { ColorAnimation { duration: 100 } }

                    Text {
                        id: optText
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: 1
                        text: opt.modelData[1]
                        font.family: "Newsreader"
                        font.pixelSize: 18
                        color: opt.on ? (opt.warn ? "#ffffff" : theme.textOnAccent)
                            : (optHover.hovered || opt.cursor ? win.ink : win.dim)
                        renderType: Text.NativeRendering
                    }

                    HoverHandler { id: optHover; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            win.cursorRow = sr.rowIndex
                            win.cursorOpt = opt.index
                            win.apply(sr.row.key, opt.val)
                        }
                    }
                }
            }
        }
    }
}
