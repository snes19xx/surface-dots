// Weather and battery above the footer prompt.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

Row {
    id: status
    height: 36
    spacing: 32

    readonly property string glyphFont: "Iosevka Nerd Font"


    // Script caches for 30 min
    property var weather: null
    Process {
        id: weatherProc
        command: ["bash", Quickshell.env("HOME") + "/.config/quickshell/lib/weather.sh"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try { status.weather = JSON.parse(text) } catch (e) {}
            }
        }
    }
    Timer {
        interval: 10 * 60 * 1000
        running: true
        repeat: true
        onTriggered: weatherProc.running = true
    }

    // Mono glyphs, not emoji
    function weatherGlyph(id) {
        var h = new Date().getHours()
        var night = h < 6 || h >= 18
        if (id === 800) return night ? "\u{f0594}" : "\u{f0599}"
        if (id === 801 || id === 802) return night ? "\u{f0f31}" : "\u{f0595}"
        if (id >= 803 && id <= 804) return "\u{f0590}"
        if (id >= 200 && id < 300) return "\u{f0593}"
        if (id >= 300 && id < 600) return id >= 502 && id < 600 ? "\u{f0596}" : "\u{f0597}"
        if (id >= 600 && id < 700) return "\u{f0598}"
        if (id >= 700 && id < 800) return "\u{f0591}"
        return "\u{f0590}"
    }

    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        visible: status.weather !== null && status.weather.desc !== "Offline"

        Text {
            anchors.verticalCenter: parent.verticalCenter
            renderType: Text.NativeRendering
            text: status.weather ? status.weatherGlyph(status.weather.id) : ""
            font.family: status.glyphFont
            font.pixelSize: 22
            color: root.colInkFaint
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            renderType: Text.NativeRendering
            text: status.weather ? status.weather.desc + ", " + status.weather.temp : ""
            font.family: root.fontItalic2
            font.italic: true
            font.pixelSize: 22
            color: root.colInkSoft
        }
    }


    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery !== null && battery.isPresent
    readonly property int percent: hasBattery ? Math.round(battery.percentage * 100) : 0
    readonly property bool charging: hasBattery
        && (battery.state === UPowerDeviceState.Charging || battery.state === UPowerDeviceState.FullyCharged)
    readonly property color batteryColor: charging ? root.accent
        : percent <= 15 ? root.colWrong : root.colInkSoft

    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        visible: status.hasBattery

        Text {
            anchors.verticalCenter: parent.verticalCenter
            renderType: Text.NativeRendering
            text: status.percent + "%"
            font.family: root.fontMono
            font.pixelSize: 22
            color: status.batteryColor
        }

        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: 29; height: 13

            Rectangle {
                id: cell
                width: 26; height: 13
                radius: 2
                color: "transparent"
                border.color: status.batteryColor
                border.width: 1

                Rectangle {
                    x: 2; y: 2
                    height: parent.height - 4
                    width: Math.max(1, (parent.width - 4) * status.percent / 100)
                    radius: 1
                    color: status.batteryColor
                    opacity: 0.85
                }
            }
            Rectangle {
                anchors.left: cell.right
                anchors.leftMargin: 1
                anchors.verticalCenter: cell.verticalCenter
                width: 2; height: 5
                color: status.batteryColor
            }
        }

        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: status.charging
            renderType: Text.NativeRendering
            text: "\u{f140b}"
            font.family: status.glyphFont
            font.pixelSize: 18
            color: root.accent
        }
    }
}
