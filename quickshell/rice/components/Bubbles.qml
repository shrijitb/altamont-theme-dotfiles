import QtQuick
import qs
import qs.services

// Little rounded bubbles that rise and fall with the music.
Row {
    id: root
    property int bars: 6            // how many of the visualizer's bars to show (spread evenly)
    property real maxHeight: 16
    property int barWidth: 4
    property color tint: Theme.accent
    spacing: 2
    visible: Visualizer.playing && Visualizer.available
    height: maxHeight

    Repeater {
        model: root.bars
        delegate: Rectangle {
            required property int index
            // average this bubble's share of the bands (picking one band skipped most of the music)
            readonly property real level: {
                const per = Visualizer.count / root.bars;
                const a = Math.floor(index * per), b = Math.max(a + 1, Math.floor((index + 1) * per));
                let sum = 0;
                for (let i = a; i < b; i++) sum += Visualizer.levels[i] ?? 0;
                return sum / (b - a);
            }
            width: root.barWidth
            // square-root curve: quiet upper bands still move visibly next to the bass.
            // Snapped to whole even pixels so both edges stay on the pixel grid around the centre:
            // fractional heights made the anti-aliased edges shimmer at 120 fps ("shaking").
            readonly property int target: 2 * Math.round(root.maxHeight * Math.sqrt(level) / 2)
            height: Math.max(4, target)
            y: Math.round((root.height - height) / 2)
            radius: width / 2
            antialiasing: true
            color: root.tint
            // no height animation: Visualizer already smooths (fast rise, gentle fall) at 120 fps,
            // and a second smoothing layer lagged behind the beat and wobbled
        }
    }
}
