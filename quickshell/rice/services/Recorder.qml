pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Screen recording with gpu-screen-recorder (hardware encode on the RX 9060 XT).
// Saves to ~/Videos/Recording <date>.mp4. Stopping sends SIGINT so the file is finalised.
Singleton {
    id: root
    readonly property bool recording: proc.running
    property string lastFile: ""
    property date startedAt: new Date()

    function toggle() { recording ? stop() : start(); }
    function start() {
        const dir = Quickshell.env("HOME") + "/Videos";
        lastFile = dir + "/Recording " + Qt.formatDateTime(new Date(), "yyyy-MM-dd h.mm.ss AP") + ".mp4";
        proc.command = ["sh", "-c", 'mkdir -p "$1" && exec gpu-screen-recorder -w screen -f 60 -a default_output -o "$2"', "sh", dir, lastFile];
        startedAt = new Date();
        proc.running = true;
    }
    function stop() { Quickshell.execDetached(["pkill", "-INT", "-f", "^gpu-screen-recorder "]); }

    Process {
        id: proc
        onExited: (code, status) => {
            if (root.lastFile)
                Quickshell.execDetached(["notify-send", "-a", "Screen recording", "-i", "media-record",
                                         "Recording saved", root.lastFile.split("/").pop()]);
        }
    }
}
