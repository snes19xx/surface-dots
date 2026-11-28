////////////////
// [Stellarium SDDM theme by @snes19xx]
//
// ShapeGlyph.qml, copied from the SDDM theme for the Quickshell lock.
// Astronomy inspired glyphs for password chars. Trimmed to the kinds the lock's
// password field draws.
//
////////////////

import QtQuick 2.15

Item {
    id: root
    property string kind: "star"
    property real size: 18
    property color color: "#ece6d6"

    width: size
    height: size

    Canvas {
        id: cv
        anchors.fill: parent
        antialiasing: true
        onPaint: {
            var ctx = getContext("2d");
            ctx.reset();
            var s = width;
            var c = s / 2;
            var r = s * 0.38;
            ctx.fillStyle = root.color;
            ctx.strokeStyle = root.color;
            ctx.lineWidth = 1.2;

            if (root.kind === "star") {
                var R = r * 1.08, r2 = R * 0.42;
                ctx.beginPath();
                for (var i = 0; i < 10; i++) {
                    var a = -Math.PI/2 + i * Math.PI / 5;
                    var rad = (i % 2 === 0) ? R : r2;
                    if (i===0) ctx.moveTo(c + rad*Math.cos(a), c + rad*Math.sin(a));
                    else ctx.lineTo(c + rad*Math.cos(a), c + rad*Math.sin(a));
                }
                ctx.closePath();
                ctx.fill();
            } else if (root.kind === "crescent") {
                ctx.beginPath();
                ctx.arc(c, c, r, 0, Math.PI*2);
                ctx.fill();
                ctx.globalCompositeOperation = "destination-out";
                ctx.beginPath();
                ctx.arc(c + r*0.42, c - r*0.18, r*0.95, 0, Math.PI*2);
                ctx.fill();
                ctx.globalCompositeOperation = "source-over";
            } else if (root.kind === "saturn") {
                var tilt = -18 * Math.PI / 180;
                var rX = r * 1.48;
                var rY = r * 0.30;

                ctx.save();
                ctx.translate(c, c);
                ctx.rotate(tilt);
                ctx.scale(1.0, rY / rX);
                ctx.beginPath();
                ctx.arc(0, 0, rX, Math.PI, Math.PI * 2);
                ctx.restore();
                ctx.lineWidth = 1.4;
                ctx.globalAlpha = 0.35;
                ctx.stroke();
                ctx.globalAlpha = 1.0;

                ctx.beginPath();
                ctx.arc(c, c, r * 0.64, 0, Math.PI * 2);
                ctx.fill();

                ctx.save();
                ctx.translate(c, c);
                ctx.rotate(tilt);
                ctx.scale(1.0, rY / rX);
                ctx.beginPath();
                ctx.arc(0, 0, rX, 0, Math.PI);
                ctx.restore();
                ctx.lineWidth = 1.4;
                ctx.stroke();
            } else if (root.kind === "sun") {
                ctx.beginPath();
                ctx.arc(c, c, r*0.55, 0, Math.PI*2);
                ctx.fill();
                ctx.lineCap = "round";
                for (var j = 0; j < 8; j++) {
                    var aj = j * Math.PI/4;
                    ctx.beginPath();
                    ctx.moveTo(c + Math.cos(aj) * r * 0.78, c + Math.sin(aj) * r * 0.78);
                    ctx.lineTo(c + Math.cos(aj) * r * 1.12, c + Math.sin(aj) * r * 1.12);
                    ctx.stroke();
                }
            } else if (root.kind === "ring") {
                ctx.beginPath();
                ctx.arc(c, c, r, 0, Math.PI*2);
                ctx.lineWidth = 1.4;
                ctx.stroke();
            } else if (root.kind === "sparkle") {
                var Rs = r * 1.05;
                ctx.beginPath();
                ctx.moveTo(c, c-Rs);
                ctx.lineTo(c+Rs*0.32, c);
                ctx.lineTo(c, c+Rs);
                ctx.lineTo(c-Rs*0.32, c);
                ctx.fill();

                ctx.globalAlpha = 0.95;
                ctx.beginPath();
                ctx.moveTo(c-Rs, c);
                ctx.lineTo(c, c+Rs*0.32);
                ctx.lineTo(c+Rs, c);
                ctx.lineTo(c, c-Rs*0.32);
                ctx.fill();
                ctx.globalAlpha = 1.0;
            } else if (root.kind === "nova") {
                ctx.beginPath();
                ctx.arc(c, c, r*0.35, 0, Math.PI*2);
                ctx.fill();
                ctx.lineCap = "round";
                for(var kn=0; kn<6; kn++){
                    var an = -Math.PI/2 + kn * Math.PI / 3;
                    ctx.beginPath();
                    ctx.moveTo(c + Math.cos(an)*r*0.5, c + Math.sin(an)*r*0.5);
                    ctx.lineTo(c + Math.cos(an)*r*1.2, c + Math.sin(an)*r*1.2);
                    ctx.stroke();
                }
            } else if (root.kind === "planet") {
                ctx.beginPath();
                ctx.arc(c, c, r*0.78, 0, Math.PI*2);
                ctx.fill();
                ctx.globalAlpha = 0.7;
                ctx.lineWidth = 1;
                ctx.beginPath();
                ctx.ellipse(c, c, r*1.25, r*0.28, 0, 0, Math.PI*2);
                ctx.stroke();
                ctx.globalAlpha = 1.0;
            } else if (root.kind === "halo") {
                ctx.beginPath();
                ctx.arc(c, c, r*0.5, 0, Math.PI*2);
                ctx.fill();
                ctx.lineWidth = 1.3;
                ctx.beginPath();
                ctx.arc(c, c, r*0.92, 0, Math.PI*2);
                ctx.stroke();
                ctx.globalAlpha = 0.75;
                for (var hi = 0; hi < 4; hi++) {
                    var ha = hi * Math.PI / 2;
                    ctx.beginPath();
                    ctx.arc(c + Math.cos(ha)*r*0.92, c + Math.sin(ha)*r*0.92, r*0.11, 0, Math.PI*2);
                    ctx.fill();
                }
                ctx.globalAlpha = 1.0;
            }
        }
    }

    onColorChanged: cv.requestPaint()
    onKindChanged: cv.requestPaint()
}
