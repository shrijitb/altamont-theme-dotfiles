import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris
import qs
import qs.components
import qs.services

// Compact: note + title. Full: prev / play-pause / next + title — artist.
RowLayout {
    id: root
    property bool full: false
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: 120 } }
    signal primary()
    readonly property string pageName: "media"
    readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? Mpris.players.values[0] ?? null
    readonly property bool available: player !== null
    spacing: 4

    onPrimary: if (player) player.togglePlaying()

    IconButton { visible: root.full; glyph: Icons.prev; size: 28; onClicked: if (root.player) root.player.previous() }
    IconButton {
        glyph: root.player && root.player.isPlaying ? Icons.pause : Icons.play
        size: 28
        onClicked: root.primary()
    }
    IconButton { visible: root.full; glyph: Icons.next; size: 28; onClicked: if (root.player) root.player.next() }
    Label {
        Layout.leftMargin: 4
        text: {
            if (!root.player) return "";
            const t = root.player.trackTitle || root.player.identity;
            return root.full && root.player.trackArtist ? t + "  —  " + root.player.trackArtist : t;
        }
        Layout.maximumWidth: root.full ? 360 : 160
    }
    Bubbles {
        visible: root.full && Visualizer.playing && Visualizer.available
        Layout.leftMargin: 10
        bars: 24
        maxHeight: 20
    }
}
