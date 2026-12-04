import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import qs
import qs.bar
import qs.components
import qs.services

// Home tile (step 6). Glass cards over the live wallpaper: clock + calendar, now playing, weather,
// system health, watchlist. While it is up the wallpaper is raised over the windows (they stay open behind
// it). Two ways in:
//  - idle: after 10 min without input it opens by itself, and any key or mouse movement hides it again.
//    Not over a fullscreen window, or while a game, Discord or a browser is on the shown workspace.
//  - Super+H: stays until Escape or Super+H.
PanelWindow {
    id: root
    required property var modelData
    screen: modelData

    property bool summoned: false     // Super+H
    property bool idleShown: false    // 10 min without input
    property string blockedBy: ""     // why the last idle did not open it (for the checks)
    readonly property bool shown: summoned || idleShown

    visible: shown || grid.opacity > 0.01   // stay mapped until the fade-out finishes
    WlrLayershell.namespace: "rice-home"
    WlrLayershell.layer: WlrLayer.Overlay
    // takes the keyboard so a wake-up key press never lands in a window hidden behind the wallpaper
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    // Hyprland draws a fullscreen window over the Top layer, so the raised wallpaper can't cover it: a Super+H
    // tile over a fullscreen game/video gets the dark backdrop instead
    color: summoned && fullscreenHere ? Qt.rgba(0, 0, 0, 0.5) : "transparent"

    function toggle() {
        // Super+H on an idle tile: pressing Super already hid it (input), so the toggle that follows closes,
        // instead of reopening it as a sticky Super+H tile
        if (!summoned && Date.now() - idleHiddenAt < 1500) { idleHiddenAt = 0; return; }
        summoned = !summoned;
        if (summoned) { keys.forceActiveFocus(); probe(false); }
    }
    function dismiss() { summoned = false; idleShown = false; }
    onShownChanged: if (!shown) health.running = false

    Item {
        id: keys
        focus: true
        Keys.onEscapePressed: root.dismiss()
    }

    // ---------- idle ----------
    // Media playing inhibits idle for the screen locker, but not here: the tile has a now-playing card.
    IdleMonitor {
        id: idleMon
        timeout: 600
        respectInhibitors: false
        onIsIdleChanged: if (isIdle) root.probe(true); else root.wake()
    }
    property double idleHiddenAt: 0
    function wake() { if (idleShown) idleHiddenAt = Date.now(); idleShown = false; }

    // Games (Steam/Proton, gamescope, Wine *.exe, Minecraft) and fullscreen windows block it on EVERY screen:
    // the tile takes the keyboard, which a game on the other screen must keep (a controller is no Wayland
    // input). Discord, browsers and video players block it only on the screen that shows them.
    // Classes may come reverse-DNS (Flatpak): org.mozilla.firefox, com.brave.Browser, dev.vencord.Vesktop.
    readonly property var gameRe: /^(steam_app_.*|gamescope|.*\.exe|minecraft.*)$/i
    readonly property var exceptionRe: /^(.*\.)?(steam_app_.*|gamescope|.*\.exe|minecraft.*|vesktop|discord|webcord|legcord|firefox.*|zen.*|librewolf|floorp|waterfox|chromium.*|google-chrome.*|brave-browser.*|browser|vivaldi.*|microsoft-edge.*|opera|.*qutebrowser|epiphany|vlc|mpv|celluloid|haruna)$/i
    function isException(cls) { return exceptionRe.test(cls ?? ""); }

    // What is on screen right now, asked from hyprctl (Quickshell's cached toplevel data and the workspace
    // hasfullscreen flag are unreliable here; see Wallpaper.qml). Matched by workspace NAME, each monitor's open
    // special workspace included. Records blockedBy (why an idle tile would not open) and fullscreenHere.
    property bool fullscreenHere: false
    property bool probeForIdle: false
    function probe(forIdle) { probeForIdle = probeForIdle || forIdle; probeProc.running = true; }
    Process {
        id: probeProc
        // RS (0x1e) separates the two answers; printf, so it doesn't depend on which shell /bin/sh is
        command: ["sh", "-c", "hyprctl clients -j; printf '\\036'; hyprctl monitors -j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let why = "", fsHere = false;
                try {
                    const parts = text.split("\u001e");
                    const clients = JSON.parse(parts[0]), mons = JSON.parse(parts[1]);
                    const shownOn = mon => [mon.activeWorkspace?.name, mon.specialWorkspace?.name].filter(n => n);
                    const m = mons.find(x => x.name === root.screen.name);
                    const here = m ? shownOn(m) : [];
                    const anywhere = [];                       // (no Array.flatMap in Qt's JS engine)
                    for (const x of mons) anywhere.push(...shownOn(x));
                    for (const c of clients) {
                        const ws = c.workspace?.name;
                        const fs = ((c.fullscreen ?? 0) & 2) !== 0;
                        if (fs && here.includes(ws)) fsHere = true;
                        if (why !== "") continue;
                        if (anywhere.includes(ws) && (fs || root.gameRe.test(c.class ?? "") || c.contentType === "game"))
                            why = (fs ? "fullscreen:" : "app:") + c.class;
                        else if (here.includes(ws) && (root.isException(c.class) || c.contentType === "video"))
                            why = "app:" + c.class;
                    }
                } catch (e) { why = "probe failed: " + e; }
                root.fullscreenHere = fsHere;
                if (root.probeForIdle) {
                    root.blockedBy = why;
                    // only if still idle: input may have arrived while hyprctl answered
                    if (why === "" && (idleMon.isIdle || root.simulatedIdle)) root.idleShown = true;
                }
                root.probeForIdle = false;
                root.simulatedIdle = false;
            }
        }
    }
    property bool simulatedIdle: false   // checks: stand-in for 10 min without input
    function simulateIdle() { simulatedIdle = true; probe(true); }

    // ---------- data ----------
    property var weather: ({})
    FileView {
        id: weatherFile
        path: Quickshell.env("HOME") + "/.cache/rice/weather.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.weather = JSON.parse(text()); } catch (e) {} }
    }

    // On first boot the caches may not exist yet, and a watch on a missing file never fires:
    // retry while the tile is visible and still has no data.
    Timer {
        interval: 20000; repeat: true
        running: root.shown && root.weather.temp === undefined
        onTriggered: weatherFile.reload()
    }

    property var hw: ({})
    Process {
        id: health
        command: [Quickshell.env("HOME") + "/.local/bin/rice-health"]
        stdout: StdioCollector { onStreamFinished: { try { root.hw = JSON.parse(text); } catch (e) {} } }
    }
    // only while visible: no cost when the tile is hidden behind windows
    Timer { interval: 3000; repeat: true; triggeredOnStart: true; running: root.shown; onTriggered: health.running = true }

    readonly property var player: Mpris.players.values.find(p => p.isPlaying) ?? Mpris.players.values[0] ?? null

    readonly property var weatherGlyph: ({
        clear: weather.is_day === false ? Icons.g(0xF0594) : Icons.g(0xF0599),
        partly: weather.is_day === false ? Icons.g(0xF0F31) : Icons.g(0xF0595),
        cloudy: Icons.g(0xF0590), fog: Icons.g(0xF0591), drizzle: Icons.g(0xF0597),
        rain: Icons.g(0xF0596), snow: Icons.g(0xF0598), storm: Icons.g(0xF0593)
    })

    // ---------- layout: three columns, centred ----------
    RowLayout {
        id: grid
        anchors.centerIn: parent
        spacing: 18
        opacity: root.shown ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutQuint } }

        // left: clock + calendar, weather
        ColumnLayout {
            Layout.alignment: Qt.AlignTop
            spacing: 18
            Glass {
                Layout.preferredWidth: 340
                implicitHeight: cal.implicitHeight + 36
                MouseArea { anchors.fill: parent }   // clicks inside cards don't dismiss
                Calendar { id: cal; anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 } }
            }
            Glass {
                Layout.preferredWidth: 340
                implicitHeight: 128
                MouseArea { anchors.fill: parent }
                RowLayout {
                    anchors { fill: parent; margins: 18 }
                    spacing: 16
                    Glyph {
                        text: root.weatherGlyph[root.weather.icon] ?? Icons.g(0xF0590)
                        font.pixelSize: 46
                        color: Theme.accent
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        RowLayout {
                            Label { text: root.weather.temp !== undefined ? root.weather.temp + "°" : "–"; font.family: Theme.fontHeading; font.pixelSize: 30; font.weight: Font.DemiBold }
                            Label { text: root.weather.condition ?? "No data yet"; color: Theme.textMuted; Layout.leftMargin: 6 }
                        }
                        Label {
                            text: root.weather.high !== undefined
                                  ? "H " + root.weather.high + "°  L " + root.weather.low + "°  · feels " + root.weather.feels + "°"
                                  : ""
                            color: Theme.textMuted; font.pixelSize: 12
                        }
                        Label {
                            text: root.weather.sunrise ? (root.weather.place ? root.weather.place + " · " : "") + "↑ " + root.weather.sunrise + "  ↓ " + root.weather.sunset
                                  + (root.weather.stale ? "  · stale" : "") : (root.weather.place ?? "")
                            color: Theme.textMuted; font.pixelSize: 11
                        }
                    }
                }
            }
        }

        // middle: now playing, system health
        ColumnLayout {
            Layout.alignment: Qt.AlignTop
            spacing: 18
            Glass {
                Layout.preferredWidth: 380
                implicitHeight: 150
                MouseArea { anchors.fill: parent }
                RowLayout {
                    anchors { fill: parent; margins: 18 }
                    spacing: 16
                    Rectangle {
                        Layout.preferredWidth: 114; Layout.preferredHeight: 114
                        radius: Theme.radiusSmall
                        color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.06)
                        clip: true
                        Image {
                            anchors.fill: parent
                            source: root.player?.trackArtUrl ?? ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            visible: status === Image.Ready
                        }
                        Glyph { anchors.centerIn: parent; visible: !(root.player?.trackArtUrl); text: Icons.g(0xF075A); font.pixelSize: 36; color: Theme.textMuted }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 4
                        Label { Layout.fillWidth: true; text: root.player ? (root.player.trackTitle || root.player.identity) : "Nothing playing"; font.weight: Font.DemiBold; font.pixelSize: 15 }
                        Label { Layout.fillWidth: true; text: root.player?.trackArtist ?? ""; color: Theme.textMuted; font.pixelSize: 12 }
                        Item { Layout.fillHeight: true }
                        RowLayout {
                            visible: root.player !== null
                            spacing: 2
                            IconButton { glyph: Icons.prev; onClicked: root.player.previous() }
                            IconButton { glyph: root.player?.isPlaying ? Icons.pause : Icons.play; size: 34; onClicked: root.player.togglePlaying() }
                            IconButton { glyph: Icons.next; onClicked: root.player.next() }
                            Item { Layout.fillWidth: true }
                            Bubbles { bars: 8; maxHeight: 18 }
                        }
                    }
                }
            }
            Glass {
                Layout.preferredWidth: 380
                implicitHeight: hcol.implicitHeight + 36
                MouseArea { anchors.fill: parent }
                ColumnLayout {
                    id: hcol
                    anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
                    spacing: 12
                    Label { text: "System"; font.family: Theme.fontHeading; font.pixelSize: 16; font.weight: Font.DemiBold }
                    // Fixed rows; only the values bind to root.hw. (A model rebuilt from root.hw on
                    // every poll recreated the rows, so each bar re-grew from empty every 3 s.)
                    Repeater {
                        model: ["cpu", "gpu", "mem", "disk"]
                        delegate: RowLayout {
                            id: statRow
                            required property string modelData
                            readonly property var hw: root.hw
                            readonly property string name: ({ cpu: "CPU", gpu: "GPU", mem: "Memory", disk: "Disk" })[modelData]
                            readonly property string glyph: ({ cpu: Icons.g(0xF061A), gpu: Icons.g(0xF08AE), mem: Icons.g(0xF035B), disk: Icons.g(0xF02CA) })[modelData]
                            readonly property var pct: modelData === "cpu" ? hw.cpu_pct
                                                     : modelData === "gpu" ? hw.gpu_pct
                                                     : modelData === "mem" ? (hw.mem ? 100 * hw.mem.used_gb / hw.mem.total_gb : null)
                                                     : (hw.disk ? hw.disk.used_pct : null)
                            readonly property string extra: modelData === "cpu" ? (hw.cpu_temp != null ? hw.cpu_temp + "°C" : "")
                                                          : modelData === "gpu" ? (hw.gpu_temp != null ? hw.gpu_temp + "°C" : "")
                                                          : modelData === "mem" ? (hw.mem ? hw.mem.used_gb.toFixed(1) + " / " + Math.round(hw.mem.total_gb) + " GB" : "")
                                                          : (hw.disk ? hw.disk.free_gb + " GB free" : "")
                            Layout.fillWidth: true
                            spacing: 10
                            Glyph { text: statRow.glyph; color: Theme.textMuted; font.pixelSize: 16 }
                            Label { text: statRow.name; Layout.preferredWidth: 58; font.pixelSize: 12 }
                            Rectangle {
                                Layout.fillWidth: true
                                implicitHeight: 6; radius: 3
                                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.10)
                                Rectangle {
                                    width: parent.width * Math.max(0, Math.min(1, (statRow.pct ?? 0) / 100))
                                    height: parent.height; radius: 3
                                    color: (statRow.pct ?? 0) > 85 ? Theme.ochre : Theme.accent
                                    Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                                }
                            }
                            Label { text: statRow.extra; color: Theme.textMuted; font.pixelSize: 11; Layout.preferredWidth: 96; horizontalAlignment: Text.AlignRight }
                        }
                    }
                }
            }
        }

        // right: watchlist
        TickerCard {
            Layout.alignment: Qt.AlignTop
            Layout.preferredWidth: 400
            MouseArea { anchors.fill: parent; z: -1 }
        }
    }
}
