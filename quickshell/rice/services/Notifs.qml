pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Notifications

// The shell's own notification server (no second daemon).
Singleton {
    id: root

    property bool dnd: false
    property var popups: []          // notifications currently shown as pop-ups
    property var times: ({})         // id -> Date received
    property var deadlines: ({})     // id -> ms timestamp when the pop-up should go (0 = stays)
    property var held: ({})          // id -> true while the pointer is over its pop-up
    readonly property var history: server.trackedNotifications.values.slice().reverse()
    readonly property int count: history.length

    function received(n) {
        const t = Object.assign({}, times);
        t[n.id] = new Date();
        times = t;
        const critical = n.urgency === NotificationUrgency.Critical;
        const timeout = n.expireTimeout > 0 ? Math.min(n.expireTimeout * 1000, 15000) : 6000;
        const d = Object.assign({}, deadlines);
        d[n.id] = critical ? 0 : Date.now() + timeout;
        deadlines = d;
        if (!dnd || critical) popups = [n, ...popups.filter(p => p !== n)].slice(0, 4);
        n.closed.connect(() => root.dropPopup(n));
    }
    function dropPopup(n) { popups = popups.filter(p => p !== n); }
    // Hovering a pop-up pauses its countdown; leaving restarts a short grace period.
    function hold(n, on) {
        const h = Object.assign({}, held); h[n.id] = on; held = h;
        if (!on && deadlines[n.id] > 0) {
            const d = Object.assign({}, deadlines); d[n.id] = Math.max(d[n.id], Date.now() + 2500); deadlines = d;
        }
    }

    // One clock for all pop-ups, so redrawing the stack never restarts anyone's countdown.
    Timer {
        interval: 250
        repeat: true
        running: root.popups.length > 0
        onTriggered: {
            const now = Date.now();
            const keep = root.popups.filter(n => root.held[n.id] || !(root.deadlines[n.id] > 0) || root.deadlines[n.id] > now);
            if (keep.length !== root.popups.length) root.popups = keep;
        }
    }
    function timeOf(n) { return times[n.id] ? Qt.formatTime(times[n.id], "h:mm AP") : ""; }
    function clearAll() { for (const n of server.trackedNotifications.values.slice()) n.dismiss(); popups = []; }
    function invokeDefault(n) {
        const a = n.actions.find(x => x.identifier === "default") ?? n.actions[0];
        if (a) a.invoke(); else n.dismiss();
    }

    NotificationServer {
        id: server
        keepOnReload: true
        persistenceSupported: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: false
        actionsSupported: true
        imageSupported: true
        onNotification: n => {
            n.tracked = true;
            root.received(n);
        }
    }
}
