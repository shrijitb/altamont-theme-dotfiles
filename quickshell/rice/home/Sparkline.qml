import QtQuick

// Tiny trendline. Repaints only when its data or colour changes.
Canvas {
    id: root
    property var points: []
    property color lineColor: "white"
    property real lineWidth: 1.6
    antialiasing: true
    renderStrategy: Canvas.Cooperative

    onPointsChanged: requestPaint()
    onLineColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        const p = points || [];
        if (p.length < 2) return;
        let lo = Math.min(...p), hi = Math.max(...p);
        if (hi - lo < 1e-9) { lo -= 1; hi += 1; }
        const pad = lineWidth;
        const sx = (width - 2 * pad) / (p.length - 1), sy = (height - 2 * pad) / (hi - lo);
        const y = v => height - pad - (v - lo) * sy;

        // soft fill under the line
        const grad = ctx.createLinearGradient(0, 0, 0, height);
        grad.addColorStop(0, Qt.rgba(lineColor.r, lineColor.g, lineColor.b, 0.22));
        grad.addColorStop(1, Qt.rgba(lineColor.r, lineColor.g, lineColor.b, 0));
        ctx.beginPath();
        ctx.moveTo(pad, height);
        for (let i = 0; i < p.length; i++) ctx.lineTo(pad + i * sx, y(p[i]));
        ctx.lineTo(pad + (p.length - 1) * sx, height);
        ctx.closePath();
        ctx.fillStyle = grad;
        ctx.fill();

        ctx.beginPath();
        for (let i = 0; i < p.length; i++) {
            if (i === 0) ctx.moveTo(pad, y(p[0])); else ctx.lineTo(pad + i * sx, y(p[i]));
        }
        ctx.lineJoin = "round";
        ctx.lineCap = "round";
        ctx.lineWidth = lineWidth;
        ctx.strokeStyle = lineColor;
        ctx.stroke();
    }
}
