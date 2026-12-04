import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import qs

// Soft dots: focused = olive pill, occupied = muted dot, empty = faint ring.
RowLayout {
    id: root
    required property var screen
    property int count: 3
    spacing: 6

    readonly property var monitor: Hyprland.monitorFor(root.screen)
    // Workspaces are numbered per monitor (m~1..m~N); show the ids on this monitor, padded to count
    readonly property var ids: {
        const onMon = Hyprland.workspaces.values.filter(w => w.monitor === monitor && w.id > 0).map(w => w.id);
        const base = onMon.length ? Math.floor((Math.min(...onMon) - 1) / count) * count : 0;
        const out = [];
        for (let i = 1; i <= count; i++) out.push(base + i);
        for (const id of onMon) if (!out.includes(id)) out.push(id);
        return out.sort((a, b) => a - b);
    }

    Repeater {
        model: root.ids
        delegate: Rectangle {
            id: dot
            required property int modelData
            readonly property var ws: Hyprland.workspaces.values.find(w => w.id === modelData) ?? null
            readonly property bool focused: root.monitor && root.monitor.activeWorkspace
                                            && root.monitor.activeWorkspace.id === modelData
            readonly property bool occupied: ws !== null && ws.toplevels.values.length > 0

            Layout.alignment: Qt.AlignVCenter
            implicitHeight: 9
            implicitWidth: focused ? 26 : 9
            radius: 4.5
            color: focused ? Theme.accent : (occupied ? Theme.textMuted : "transparent")
            border.width: focused || occupied ? 0 : 1.2
            border.color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, 0.35)
            Behavior on implicitWidth { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 180 } }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -5
                cursorShape: Qt.PointingHandCursor
                onClicked: Hyprland.dispatch("hl.dsp.focus({ workspace = " + dot.modelData + " })")
            }
        }
    }
}
