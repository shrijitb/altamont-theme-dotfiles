import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import qs
import qs.components
import qs.services
import "pages"
import "../notifications"
import "../quicksettings"

// One glass pill, centred at the top.
// - Not hovered: compact time/day.
// - Hovered: grows into the full form of the current card.
// - Click its left/right edge, or scroll on it: shuffle to the previous/next card.
// - After a few seconds without interaction it returns to the time/day card.
PanelWindow {
    id: bar
    required property var modelData
    screen: modelData

    WlrLayershell.namespace: "rice-bar"
    WlrLayershell.layer: WlrLayer.Top
    anchors { top: true; left: true; right: true }
    implicitHeight: Theme.barHeight + Theme.gap * 2 + 560   // room for the calendar / notification cards
    exclusionMode: ExclusionMode.Ignore   // float over windows: no reserved top strip
    color: "transparent"

    property bool calendarOpen: false
    property bool centerOpen: false
    property bool qsOpen: false
    // only one dropdown at a time
    onCalendarOpenChanged: if (calendarOpen) { centerOpen = false; qsOpen = false; }
    onCenterOpenChanged: if (centerOpen) { calendarOpen = false; qsOpen = false; }
    onQsOpenChanged: if (qsOpen) { calendarOpen = false; centerOpen = false; }

    mask: Region {
        Region { item: pill }
        Region { item: bar.calendarOpen ? calendarCard : null }
        Region { item: bar.centerOpen ? centerCard : null }
        Region { item: bar.qsOpen ? qsCard : null }
    }

    // ---------- cards ----------
    readonly property var cards: {
        const list = [clock, workspaces];
        if (media.available) list.push(media);
        list.push(status);
        if (Notifs.count > 0) list.push(notif);
        return list;
    }
    property int cardIndex: 0
    // Debounced: resizing the pill changes its input region, which makes the compositor send a
    // brief leave/enter. Only collapse after the pointer has really been away for 350 ms.
    property bool expanded: false
    readonly property var shown: expanded ? cards[Math.min(cardIndex, cards.length - 1)] : clock

    function shuffle(step) {
        cardIndex = (cardIndex + step + cards.length) % cards.length;
        idle.restart();
    }

    Timer {
        id: collapse
        interval: 350
        onTriggered: bar.expanded = hover.hovered
    }

    Timer {
        id: idle
        interval: 6000
        onTriggered: bar.cardIndex = 0
    }

    Glass {
        id: pill
        anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: Theme.gap }
        height: Theme.barHeight
        radius: height / 2
        readonly property int edge: bar.expanded ? 30 : 0
        width: bar.shown.implicitWidth + 32 + edge * 2
        Behavior on width { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

        HoverHandler {
            id: hover
            onHoveredChanged: {
                idle.restart();
                if (hovered) { collapse.stop(); bar.expanded = true; }
                else collapse.restart();
            }
        }

        // scroll wheel: one card per notch (down/right = next). Hi-res wheels and touchpads send
        // small deltas, so accumulate to a full 120-unit notch before moving.
        WheelHandler {
            property real acc: 0
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                const d = event.angleDelta.y !== 0 ? event.angleDelta.y : -event.angleDelta.x;
                acc += d;
                if (Math.abs(acc) < 120) return;
                const step = acc > 0 ? -1 : 1;
                acc = 0;
                collapse.stop();
                bar.expanded = true;
                if (bar.cards.length > 1) bar.shuffle(step);
            }
        }

        // card contents, cross-faded
        Item {
            id: stage
            anchors.fill: parent
            clip: true

            ClockPage { id: clock; full: bar.expanded }
            WorkspacesPage { id: workspaces; full: bar.expanded; screen: bar.modelData }
            MediaPage { id: media; full: bar.expanded }
            StatusPage { id: status; full: bar.expanded; window: bar; onQuickSettings: bar.qsOpen = !bar.qsOpen }
            NotifPage { id: notif; full: bar.expanded; onPrimary: bar.centerOpen = !bar.centerOpen }

            Component.onCompleted: {
                for (const c of [clock, workspaces, media, status, notif]) {
                    c.anchors.centerIn = stage;
                }
            }
        }

        // centre click: the card's main action (clock → calendar)
        MouseArea {
            anchors { fill: parent; leftMargin: pill.edge; rightMargin: pill.edge }
            z: -1
            onClicked: {
                idle.restart();
                if (bar.shown === clock) bar.calendarOpen = !bar.calendarOpen;
                else bar.shown.primary();
            }
        }

        // shuffle edges (only while expanded)
        Repeater {
            model: [-1, 1]
            delegate: MouseArea {
                id: edgeArea
                required property int modelData
                visible: bar.expanded && bar.cards.length > 1
                width: pill.edge
                anchors { top: parent.top; bottom: parent.bottom }
                x: modelData < 0 ? 0 : pill.width - width
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: bar.shuffle(modelData)
                Glyph {
                    anchors.centerIn: parent
                    text: edgeArea.modelData < 0 ? Icons.chevronL : Icons.chevronR
                    color: Theme.textMuted
                    opacity: edgeArea.containsMouse ? 1 : 0.45
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }
            }
        }
    }

    // pager dots under the pill while expanded
    Row {
        anchors { horizontalCenter: pill.horizontalCenter; top: pill.bottom; topMargin: 4 }
        spacing: 4
        opacity: bar.expanded ? 0.8 : 0
        Behavior on opacity { NumberAnimation { duration: 160 } }
        Repeater {
            model: bar.cards.length
            delegate: Rectangle {
                required property int index
                width: index === bar.cardIndex ? 10 : 4; height: 4; radius: 2
                color: index === bar.cardIndex ? Theme.accent : Theme.textMuted
                Behavior on width { NumberAnimation { duration: 160 } }
            }
        }
    }

    // ---------- calendar card ----------
    Glass {
        id: calendarCard
        visible: bar.calendarOpen
        anchors { horizontalCenter: pill.horizontalCenter; top: pill.bottom; topMargin: 12 }
        width: 300
        height: cal.implicitHeight + 32
        Calendar {
            id: cal
            anchors { fill: parent; margins: 16 }
        }
    }

    // ---------- notification history ----------
    Glass {
        id: centerCard
        visible: bar.centerOpen
        anchors { horizontalCenter: pill.horizontalCenter; top: pill.bottom; topMargin: 12 }
        width: 420
        height: center.implicitHeight + 32
        Center {
            id: center
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
        }
    }

    // ---------- quick settings ----------
    Glass {
        id: qsCard
        visible: bar.qsOpen
        anchors { horizontalCenter: pill.horizontalCenter; top: pill.bottom; topMargin: 12 }
        width: 460
        height: qsContent.implicitHeight + 36
        QuickSettings {
            id: qsContent
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
        }
    }

    // Each card fades in when shown
    Binding { target: clock; property: "opacity"; value: bar.shown === clock ? 1 : 0 }
    Binding { target: workspaces; property: "opacity"; value: bar.shown === workspaces ? 1 : 0 }
    Binding { target: media; property: "opacity"; value: bar.shown === media ? 1 : 0 }
    Binding { target: status; property: "opacity"; value: bar.shown === status ? 1 : 0 }
    Binding { target: notif; property: "opacity"; value: bar.shown === notif ? 1 : 0 }
}
