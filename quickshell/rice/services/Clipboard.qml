pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Clipboard history from cliphist (fed by the cliphist-text/image user services).
Singleton {
    id: root
    property var entries: []       // [{ line, id, preview, image }]

    function refresh() { list.running = true; }
    function copy(entry) {
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | cliphist decode | wl-copy', "sh", entry.line]);
    }
    function remove(entry) {
        Quickshell.execDetached(["sh", "-c", 'printf "%s" "$1" | cliphist delete', "sh", entry.line]);
        entries = entries.filter(e => e !== entry);
    }

    Process {
        id: list
        command: ["cliphist", "list"]
        property var acc: []
        onStarted: acc = []
        stdout: SplitParser {
            onRead: line => {
                const tab = line.indexOf("\t");
                if (tab < 0) return;
                const preview = line.slice(tab + 1);
                list.acc.push({ line: line, id: line.slice(0, tab), preview: preview,
                                image: preview.startsWith("[[ binary data") });
            }
        }
        onExited: root.entries = acc.slice(0, 200)
    }
}
