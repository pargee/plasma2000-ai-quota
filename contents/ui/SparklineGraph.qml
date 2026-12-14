import QtQuick

// Classic Windows 2000 Task Manager oscilloscope-style burn trajectory graph
Item {
    id: graph

    required property var theme
    property var points: []
    property string severity: "ok"

    implicitHeight: 28
    implicitWidth: 160

    BevelBox {
        anchors.fill: parent
        theme: graph.theme
        style: "sunken1"
        fillColor: graph.theme.graphBg
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        anchors.margins: 2

        onPaint: {
            var ctx = getContext("2d");
            ctx.reset();
            var w = width;
            var h = height;
            if (w <= 2 || h <= 2) return;

            // Win2000 Task Manager grid
            ctx.strokeStyle = graph.theme.graphGrid.toString();
            ctx.lineWidth = 1;
            var step = 10;
            ctx.beginPath();
            for (var gx = step; gx < w; gx += step) {
                ctx.moveTo(gx + 0.5, 0);
                ctx.lineTo(gx + 0.5, h);
            }
            for (var gy = Math.round(h / 3); gy < h; gy += Math.round(h / 3)) {
                ctx.moveTo(0, gy + 0.5);
                ctx.lineTo(w, gy + 0.5);
            }
            ctx.stroke();

            var pts = graph.points;
            if (!pts || pts.length === 0) return;

            var lineColor = graph.theme.graphLineColor(graph.severity).toString();
            ctx.strokeStyle = lineColor;
            ctx.lineWidth = 1.5;

            if (pts.length === 1) {
                var singleY = h - 2 - (Math.max(0, Math.min(100, pts[0])) / 100.0) * (h - 4);
                ctx.beginPath();
                ctx.moveTo(0, singleY);
                ctx.lineTo(w, singleY);
                ctx.stroke();
                return;
            }

            // Fill subtle translucent under-curve glow
            ctx.beginPath();
            for (var i = 0; i < pts.length; i++) {
                var px = (i / (pts.length - 1)) * w;
                var py = h - 2 - (Math.max(0, Math.min(100, pts[i])) / 100.0) * (h - 4);
                if (i === 0) ctx.moveTo(px, py);
                else ctx.lineTo(px, py);
            }
            ctx.stroke();

            // Subtle translucent area fill
            ctx.lineTo(w, h);
            ctx.lineTo(0, h);
            ctx.closePath();
            ctx.globalAlpha = 0.16;
            ctx.fillStyle = lineColor;
            ctx.fill();
            ctx.globalAlpha = 1.0;
        }
    }

    onPointsChanged: canvas.requestPaint()
    onSeverityChanged: canvas.requestPaint()
    onWidthChanged: canvas.requestPaint()
    onHeightChanged: canvas.requestPaint()
}
