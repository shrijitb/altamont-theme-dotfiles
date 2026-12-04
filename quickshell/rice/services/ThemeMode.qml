pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Day / Night / Auto override for rice-theme (reads and writes ~/.local/state/rice/override).
Singleton {
    id: root
    property string mode: "auto"
    readonly property var order: ["auto", "day", "night"]
    readonly property string label: mode === "day" ? "Day" : (mode === "night" ? "Night" : "Auto")

    function cycle() { set(order[(order.indexOf(mode) + 1) % order.length]); }
    function set(m) {
        const bin = Quickshell.env("HOME") + "/dotfiles/theme/.venv/bin/rice-theme";
        Quickshell.execDetached(["sh", "-c", '"$1" set "$2" && "$1" apply', "sh", bin, m]);
        mode = m;
    }

    FileView {
        path: Quickshell.env("HOME") + "/.local/state/rice/override"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const v = text().trim();
            root.mode = root.order.includes(v) ? v : "auto";
        }
        onLoadFailed: root.mode = "auto"
    }
}
