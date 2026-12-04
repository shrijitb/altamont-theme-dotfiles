import QtQuick
import QtQuick.Layouts
import qs
import qs.components
import qs.services

// Compact: bell + count. Full: newest notification's summary. Click → history panel.
RowLayout {
    id: root
    property bool full: false
    visible: opacity > 0.01
    Behavior on opacity { NumberAnimation { duration: 120 } }
    signal primary()
    readonly property string pageName: "notifications"
    readonly property var latest: Notifs.history.length ? Notifs.history[0] : null
    spacing: 8

    Glyph {
        text: Notifs.dnd ? Icons.bellOff : (Notifs.count > 0 ? Icons.bellDot : Icons.bell)
        color: Notifs.count > 0 ? Theme.accent : Theme.textMuted
    }
    Label { text: Notifs.count > 0 ? String(Notifs.count) : "None"; color: Theme.textMuted }
    Label {
        visible: root.full && root.latest !== null
        text: root.latest ? (root.latest.appName ? root.latest.appName + ": " : "") + root.latest.summary : ""
        Layout.maximumWidth: 380
    }
}
