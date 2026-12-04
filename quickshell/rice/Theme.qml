pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Live palette from rice-theme (~/.local/state/rice/palette.json). Colours fade when it changes.
Singleton {
    id: root

    readonly property int fadeMs: 1400

    // palette.json stores #rrggbb or #rrggbbaa; Qt wants #aarrggbb
    function qc(hex, fallback) {
        if (!hex || hex.length < 7) return fallback;
        if (hex.length === 9) return "#" + hex.slice(7, 9) + hex.slice(1, 7);
        return hex;
    }

    property string mode: "night"
    property real t: 0.0
    property var raw: ({})

    property color base: qc(raw.base, "#1b2118")
    property color surface: qc(raw.surface, "#232b20")
    property color glass: qc(raw.glass, "#8c1e261c")
    property color text: qc(raw.text, "#e9e4d2")
    property color textMuted: qc(raw.text_muted, "#b8bda6")
    property color accent: qc(raw.accent, "#9db07a")
    property color accentDeep: qc(raw.accent_deep, "#5e7a4f")
    property color sage: qc(raw.sage, "#4a5a42")
    property color ochre: qc(raw.ochre, "#d4a85a")
    property color danger: qc(raw.danger, "#d07a5e")
    property color hairline: qc(raw.hairline, "#1ae9e4d2")
    property color highlight: qc(raw.highlight, "#9db07a")
    property color highlightText: qc(raw.on_highlight, "#1b2118")

    // Glass rim: faint edge plus a brighter top highlight
    readonly property color rim: Qt.rgba(text.r, text.g, text.b, mode === "day" ? 0.16 : 0.12)
    readonly property color rimTop: Qt.rgba(1, 1, 1, mode === "day" ? 0.55 : 0.14)

    Behavior on base { ColorAnimation { duration: root.fadeMs } }
    Behavior on surface { ColorAnimation { duration: root.fadeMs } }
    Behavior on glass { ColorAnimation { duration: root.fadeMs } }
    Behavior on text { ColorAnimation { duration: root.fadeMs } }
    Behavior on textMuted { ColorAnimation { duration: root.fadeMs } }
    Behavior on accent { ColorAnimation { duration: root.fadeMs } }
    Behavior on accentDeep { ColorAnimation { duration: root.fadeMs } }
    Behavior on sage { ColorAnimation { duration: root.fadeMs } }
    Behavior on ochre { ColorAnimation { duration: root.fadeMs } }
    Behavior on danger { ColorAnimation { duration: root.fadeMs } }
    Behavior on hairline { ColorAnimation { duration: root.fadeMs } }
    Behavior on highlight { ColorAnimation { duration: root.fadeMs } }
    Behavior on highlightText { ColorAnimation { duration: root.fadeMs } }

    property string fontUi: "Figtree"
    property string fontHeading: "Nunito"
    property string fontMono: "JetBrainsMono Nerd Font"
    property string fontIcon: "JetBrainsMono Nerd Font"

    // Spacing and shape tokens (identical everywhere)
    readonly property int radius: 16
    readonly property int radiusSmall: 10
    readonly property int gap: 8
    readonly property int pad: 12
    readonly property int barHeight: 40
    readonly property int fontSize: 13

    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.local/state/rice/palette.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const d = JSON.parse(text());
                root.raw = d.current;
                root.mode = d.mode;
                root.t = d.t;
                if (d.fonts) {
                    root.fontUi = d.fonts.ui;
                    root.fontHeading = d.fonts.heading;
                    root.fontMono = d.fonts.mono;
                }
            } catch (e) {
                console.warn("Theme: bad palette.json:", e);
            }
        }
    }
}
