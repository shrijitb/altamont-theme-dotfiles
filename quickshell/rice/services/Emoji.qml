pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Emoji list from unicode-emoji's emoji-test.txt (fully-qualified entries only).
Singleton {
    id: root
    property var all: []           // [{ char, name }]

    function search(q, limit) {
        const s = q.trim().toLowerCase();
        if (!s) return all.slice(0, limit);
        const words = s.split(/\s+/);
        return all.filter(e => words.every(w => e.name.includes(w))).slice(0, limit);
    }

    // Copy it, then type it into the window that had focus before the launcher.
    function insert(ch) {
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | wl-copy; sleep 0.18; wtype -- "$1"', "sh", ch]);
    }

    FileView {
        path: "/usr/share/unicode/emoji/emoji-test.txt"
        onLoaded: {
            const out = [];
            for (const line of text().split("\n")) {
                if (!line || line.startsWith("#") || !line.includes("; fully-qualified")) continue;
                const hash = line.indexOf("#");
                if (hash < 0) continue;
                // "# 😀 E1.0 grinning face"
                const m = line.slice(hash + 1).trim().match(/^(\S+)\s+E\d+\.\d+\s+(.+)$/);
                if (m) out.push({ char: m[1], name: m[2].toLowerCase() });
            }
            root.all = out;
        }
    }
}
