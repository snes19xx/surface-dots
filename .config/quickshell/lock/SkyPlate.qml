import QtQuick

// Graph paper and the brightest northern stars, at sidereal time.
Item {
    id: plate

    property real poleX: width / 2
    property real poleY: 100
    property date now: new Date()
    property real longitude: 0
    property color ink: "#ece6d6"

    // Radius hidden under the avatar
    readonly property real poleClear: 60
    readonly property int minorStep: 16
    readonly property int majorEvery: 4
    // Equator reaches the far corners
    readonly property real pxPerDeg: Math.hypot(width / 2, height - poleY) / 90

    // Sky turns 0.25° a minute
    readonly property int minuteKey: Math.floor(now.getTime() / 60000)
    onMinuteKeyChanged: chart.requestPaint()
    onWidthChanged: chart.requestPaint()
    onHeightChanged: chart.requestPaint()
    onPoleYChanged: chart.requestPaint()

    function lstHours() {
        var jd = now.getTime() / 86400000 + 2440587.5
        var gmst = 18.697374558 + 24.06570982441908 * (jd - 2451545.0)
        return (((gmst + longitude / 15) % 24) + 24) % 24
    }

    // [RA h, Dec °, mag], J2000
    readonly property var stars: [
        [18.62, 38.78, 0.03], [5.28, 46.00, 0.08], [14.26, 19.18, -0.05], [20.69, 45.28, 1.25],
        [19.85, 8.87, 0.77],  [4.60, 16.51, 0.85], [5.92, 7.41, 0.50],    [7.76, 28.03, 1.14],
        [7.58, 31.89, 1.58],  [7.66, 5.22, 0.34],  [10.14, 11.97, 1.35],  [3.41, 49.86, 1.80],
        [11.06, 61.75, 1.80], [12.90, 55.96, 1.77], [13.79, 49.31, 1.86], [14.85, 74.16, 2.08],
        [0.68, 56.54, 2.24],  [0.95, 60.72, 2.15], [20.37, 40.26, 2.23],  [0.14, 29.09, 2.06],
        [1.16, 35.62, 2.05],  [2.06, 42.33, 2.10], [6.00, 44.95, 1.90],   [3.14, 40.96, 2.10],
        [2.12, 23.46, 2.00],  [5.44, 28.61, 1.65], [17.94, 51.49, 2.23],  [21.31, 62.59, 2.45]
    ]

    Canvas {
        id: chart
        anchors.fill: parent
        antialiasing: true

        onPaint: {
            var ctx = getContext("2d")
            ctx.reset()

            var px = plate.poleX, py = plate.poleY
            var k = plate.pxPerDeg
            var lst = plate.lstHours()
            var c = Math.round(plate.ink.r * 255) + "," + Math.round(plate.ink.g * 255) + "," + Math.round(plate.ink.b * 255)
            function inkA(a) { return "rgba(" + c + "," + a + ")" }

            // Majors drawn last for crispness
            var w = width, h = height
            var step = plate.minorStep, every = plate.majorEvery
            ctx.lineWidth = 1
            for (var pass = 0; pass < 2; pass++) {
                var major = pass === 1
                ctx.strokeStyle = inkA(major ? 0.075 : 0.032)
                ctx.beginPath()
                var i0 = -Math.ceil(px / step), i1 = Math.ceil((w - px) / step)
                for (var ix = i0; ix <= i1; ix++) {
                    if ((ix % every === 0) !== major) continue
                    var gx = Math.round(px + ix * step) + 0.5
                    ctx.moveTo(gx, 0); ctx.lineTo(gx, h)
                }
                var j0 = -Math.ceil(py / step), j1 = Math.ceil((h - py) / step)
                for (var iy = j0; iy <= j1; iy++) {
                    if ((iy % every === 0) !== major) continue
                    var gy = Math.round(py + iy * step) + 0.5
                    ctx.moveTo(0, gy); ctx.lineTo(w, gy)
                }
                ctx.stroke()
            }

            for (var i = 0; i < plate.stars.length; i++) {
                var s = plate.stars[i]
                var r = (90 - s[1]) * k
                var sa = (s[0] - lst) * Math.PI / 12
                var x = px - r * Math.sin(sa), y = py + r * Math.cos(sa)
                if (Math.abs(x - px) < plate.poleClear && Math.abs(y - py) < plate.poleClear) continue
                ctx.fillStyle = inkA(Math.max(0.18, 0.5 - s[2] * 0.12))
                ctx.beginPath()
                ctx.arc(x, y, Math.max(0.7, 1.7 - s[2] * 0.4), 0, Math.PI * 2)
                ctx.fill()
            }
        }
    }
}
