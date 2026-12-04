import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs
import qs.components
import qs.services

// Watchlist: ticker, 24 h trendline (green up / red down), gain or loss since purchase.
// Click a row to open its Yahoo Finance page. Display only: no recommendations anywhere.
// Data: ~/.cache/rice/ticker.json, written by `rice-data ticker` (dotfiles/data).
Glass {
    id: root
    readonly property string watchlist: Quickshell.env("HOME") + "/.config/rice/watchlist.txt"
    property var data: ({ rows: [], errors: [] })
    readonly property color up: Theme.mode === "day" ? "#3f7a3a" : "#8fc07a"
    readonly property color down: Theme.mode === "day" ? "#b2472e" : "#e0826a"

    implicitHeight: col.implicitHeight + 36

    FileView {
        id: cache
        path: Quickshell.env("HOME") + "/.cache/rice/ticker.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.data = JSON.parse(text()); } catch (e) {} }
    }

    // first boot: the cache may appear after the shell starts (a watch on a missing file never fires)
    Timer { interval: 20000; repeat: true; running: root.visible && !root.data.updated; onTriggered: cache.reload() }

    function stamp() {
        if (!data.updated) return "Waiting for first update";
        const t = Time.fmt(new Date(data.updated));
        const delay = data.market_open ? "Delayed ~15 min · " : "Market closed · ";
        return delay + "updated " + t;
    }

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Label { text: "Watchlist"; font.family: Theme.fontHeading; font.pixelSize: 16; font.weight: Font.DemiBold }
            Item { Layout.fillWidth: true }
            Label {
                visible: root.data.stale === true
                text: "stale"
                color: Theme.ochre
                font.pixelSize: 11
            }
            IconButton {
                size: 26
                glyph: Icons.g(0xF03EB)   // pencil
                tint: Theme.textMuted
                onClicked: Quickshell.execDetached(["gnome-text-editor", root.watchlist])
            }
        }

        Label {
            visible: (root.data.rows || []).length === 0 && (root.data.errors || []).length === 0
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            color: Theme.textMuted
            font.pixelSize: 12
            text: "Add lines like  $VTI|250.10|2.5  to ~/.config/rice/watchlist.txt (pencil opens it)."
        }

        // long lists scroll inside the card (max ~16 rows visible)
        ListView {
            id: list
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 16 * 38)
            clip: true
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            model: root.data.rows || []
            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property bool gain: modelData.gain_pct >= 0
                width: list.width
                implicitHeight: 38
                radius: Theme.radiusSmall
                color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, area.containsMouse ? 0.07 : 0)
                Behavior on color { ColorAnimation { duration: 120 } }

                RowLayout {
                    anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                    spacing: 12
                    ColumnLayout {
                        spacing: 0
                        Layout.preferredWidth: 86
                        Label { text: row.modelData.symbol; font.weight: Font.DemiBold; font.pixelSize: 13; elide: Text.ElideRight; Layout.maximumWidth: 86 }
                        Label {
                            text: "$" + row.modelData.price.toFixed(2) + (row.modelData.stale ? "  · stale" : "")
                            color: row.modelData.stale ? Theme.ochre : Theme.textMuted
                            font.pixelSize: 11
                        }
                    }
                    Sparkline {
                        visible: row.modelData.source !== "statement"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 24
                        points: row.modelData.spark
                        lineColor: row.modelData.trend === "up" ? root.up : root.down
                    }
                    Label {
                        visible: row.modelData.source === "statement"
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: "statement price"
                        color: Theme.textMuted
                        font.pixelSize: 10
                        font.italic: true
                    }
                    Label {
                        Layout.preferredWidth: 72
                        horizontalAlignment: Text.AlignRight
                        text: (row.gain ? "+" : "") + row.modelData.gain_pct.toFixed(2) + "%"
                        color: row.gain ? root.up : root.down
                        font.family: Theme.fontMono
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                    }
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Qt.openUrlExternally(row.modelData.url)
                }
            }
        }

        Repeater {
            model: root.data.errors || []
            delegate: Label {
                required property var modelData
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                color: root.down
                font.pixelSize: 11
                text: "Line " + modelData.line + ": " + modelData.message
            }
        }

        Label {
            Layout.fillWidth: true
            text: root.stamp()
            color: Theme.textMuted
            font.pixelSize: 10
        }
    }
}
