pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

// Audio levels for the pill's bubbles. cava runs only while a player is actually playing.
Singleton {
    id: root
    readonly property int count: 24
    property var levels: Array(count).fill(0)       // 0..1 per bar
    readonly property bool playing: Mpris.players.values.some(p => p.isPlaying)
    readonly property bool available: cavaCheck.found

    Process {
        id: cavaCheck
        property bool found: false
        command: ["sh", "-c", "command -v cava"]
        running: true
        stdout: SplitParser { onRead: cavaCheck.found = true }
    }

    // Keep cava alive through short pauses: restarting resets its auto-sensitivity, which then
    // overshoots and pins every bar for the first few seconds.
    property bool linger: false
    onPlayingChanged: if (playing) { linger = true; lingerTimer.stop(); } else lingerTimer.restart()
    Timer { id: lingerTimer; interval: 20000; onTriggered: root.linger = false }

    Process {
        id: cava
        running: (root.playing || root.linger) && root.available
        command: ["cava", "-p", Quickshell.shellDir + "/cava.conf"]
        stdout: SplitParser {
            onRead: line => {
                const parts = line.split(";").filter(s => s.length);
                if (parts.length < root.count) return;
                // fast attack, smooth release: follows beats without frame-to-frame jitter
                const prev = root.levels;
                root.levels = parts.slice(0, root.count).map((v, i) => {
                    const raw = root.playing ? Math.min(1, parseInt(v) / 100) : 0;
                    const p = prev[i] ?? 0;
                    return raw >= p ? p + (raw - p) * 0.5 : p + (raw - p) * 0.08;   // tuned for 120 fps: ~40 ms rise, ~300 ms fall
                });
            }
        }
        onRunningChanged: if (!running) root.levels = Array(root.count).fill(0)
    }
}
