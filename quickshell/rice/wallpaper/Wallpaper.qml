import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import qs

// Living Altamont loop (WallpaperLoop) over the stand-in, which shows until a first clip is rendered.
// Deep forest: dithered OKLab sky gradient (no banding), a crisp moon/sun with a soft halo,
// four hill layers stepping darker toward the viewer, each ridge picked out by a faint lit edge.
// Colours are the wall_* tokens in palette.toml and blend with the day/night fade.
PanelWindow {
    id: root
    required property var modelData
    screen: modelData
    WlrLayershell.namespace: "rice-wallpaper"
    // raised over the windows (Top) while the home tile is up on this screen; the windows stay open behind
    property bool raised: false
    WlrLayershell.layer: raised ? WlrLayer.Top : WlrLayer.Background
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: c("wall_sky_mid", "#0f150d")

    function c(token, fallback) { return Theme.qc(Theme.raw[token], fallback); }
    readonly property real day: Theme.t

    // ---------- sky: OKLab gradient + halo + dither (shaders/sky.frag) ----------
    ShaderEffect {
        anchors.fill: parent
        property color skyTop: root.c("wall_sky_top", "#090d08")
        property color skyMid: root.c("wall_sky_mid", "#0f150d")
        property color skyHorizon: root.c("wall_horizon", "#1c2619")
        property color orbColor: root.c("wall_orb", "#e4decb")
        property real orbStrength: root.day > 0.5 ? 0.32 : 0.16
        property vector2d resolution: Qt.vector2d(width, height)
        property vector2d orbPos: Qt.vector2d(orb.cx, orb.cy)
        property real midPos: 0.35
        property real horizonPos: 0.62
        property real orbRadius: orb.r * 5
        fragmentShader: Qt.resolvedUrl("../shaders/sky.frag.qsb")
    }

    // ---------- moon / sun with halo ----------
    Shape {
        id: orb
        readonly property real r: 46
        readonly property real cx: root.width * 0.18
        readonly property real cy: root.height * (0.26 - 0.06 * root.day)
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: 0; strokeColor: "transparent"
            fillColor: Qt.alpha(root.c("wall_orb", "#e4decb"), 0.92)
            PathAngleArc { centerX: orb.cx; centerY: orb.cy; radiusX: orb.r; radiusY: orb.r; startAngle: 0; sweepAngle: 360 }
        }
    }

    // ---------- hills (back to front) ----------
    // y = horizon height (fraction), amp = ridge height, waves = [freq, phase, weight]...
    readonly property var hills: [
        { y: 0.60, amp: 0.070, tone: "wall_hill_far",   ridge: 0.55, waves: [[1.1, 0.6, 1.0], [2.9, 1.9, 0.35], [6.3, 0.2, 0.08]] },
        { y: 0.68, amp: 0.075, tone: "wall_hill_mid",   ridge: 0.45, waves: [[0.9, 2.3, 1.0], [2.3, 0.4, 0.40], [5.1, 3.0, 0.08]] },
        { y: 0.78, amp: 0.065, tone: "wall_hill_near",  ridge: 0.35, waves: [[1.4, 4.1, 1.0], [3.3, 2.2, 0.30], [7.0, 1.0, 0.06]] },
        { y: 0.90, amp: 0.050, tone: "wall_hill_front", ridge: 0.25, waves: [[0.8, 5.2, 1.0], [2.0, 0.9, 0.45], [5.7, 2.6, 0.07]] }
    ]

    function ridge(m) {
        const pts = [];
        const n = 120, w = root.width, h = root.height;
        for (let i = 0; i <= n; i++) {
            const u = i / n;
            let s = 0;
            for (const wv of m.waves) s += wv[2] * Math.sin(u * Math.PI * 2 * wv[0] + wv[1]);
            pts.push(Qt.point(w * u, h * (m.y - m.amp * s)));
        }
        return pts;
    }

    Repeater {
        model: root.hills
        delegate: Shape {
            id: hill
            required property var modelData
            readonly property var crest: root.ridge(modelData)
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            // body: one closed outline
            ShapePath {
                strokeWidth: 0; strokeColor: "transparent"
                fillColor: root.c(hill.modelData.tone, "#101a0f")
                PathPolyline {
                    path: [Qt.point(0, root.height)].concat(hill.crest, [Qt.point(root.width, root.height), Qt.point(0, root.height)])
                }
            }
            // lit ridge line
            ShapePath {
                strokeWidth: 1.6
                strokeColor: Qt.alpha(root.c("wall_ridge", "#34492e"), hill.modelData.ridge)
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathPolyline { path: hill.crest }
            }
        }
    }

    // ---------- living wallpaper: covers the stand-in once a clip exists ----------
    property alias loop: loopItem
    readonly property var hyprMonitor: Hyprland.monitorFor(root.screen)
    // Fullscreen game/video on this monitor? Asked straight from `hyprctl clients -j` on each relevant event:
    // Hyprland's workspace "hasfullscreen" flag and Quickshell's cached toplevel data both stayed false/0 while
    // a window was fullscreen (checked 2026-12-02), so neither can be trusted.
    property bool fullscreenHere: false
    Process {
        id: fsProbe
        // clients + monitors in one go; matched by workspace NAME (this Hyprland gives clients a name, no id),
        // and the monitor's open special workspace (scratchpad) counts too
        command: ["sh", "-c", "hyprctl clients -j; echo '\\x1e'; hyprctl monitors -j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const parts = text.split("\\x1e");
                    const clients = JSON.parse(parts[0]), mons = JSON.parse(parts[1]);
                    const m = mons.find(x => x.name === root.screen.name);
                    if (!m) return;
                    const here = [m.activeWorkspace?.name, m.specialWorkspace?.name].filter(n => n);
                    root.fullscreenHere = clients.some(c => (c.fullscreen ?? 0) > 0 && here.includes(c.workspace?.name));
                } catch (e) {}
            }
        }
    }
    Connections {
        target: Hyprland
        function onRawEvent(ev) {
            if (["fullscreen", "workspace", "workspacev2", "closewindow", "movewindow", "movewindowv2", "focusedmon", "openwindow"].includes(ev.name))
                fsSettle.restart();
        }
    }
    Timer { id: fsSettle; interval: 150; onTriggered: fsProbe.running = true }
    Component.onCompleted: fsSettle.restart()
    WallpaperLoop {
        id: loopItem
        paused: root.fullscreenHere
        // Hyprland's own (possibly fractional) monitor scale: QScreen rounds 1.5 up to 2
        dpr: root.hyprMonitor?.lastIpcObject?.scale ?? root.screen?.devicePixelRatio ?? 1
    }
}
