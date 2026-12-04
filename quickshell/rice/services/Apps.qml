pragma Singleton
import QtQuick
import Quickshell

// App search and launching. Apps start as systemd units via uwsm (like Noctalia did).
Singleton {
    id: root

    readonly property var all: DesktopEntries.applications.values.filter(e => !e.noDisplay)
    property var pinnedIds: ["kitty", "firefox", "org.kde.dolphin", "steam", "spotify-launcher"]
    readonly property var pinned: pinnedIds.map(id => DesktopEntries.byId(id)).filter(e => e)

    function icon(entryOrAppId) {
        if (!entryOrAppId) return Quickshell.iconPath("application-x-executable");
        if (typeof entryOrAppId === "string") {
            const e = DesktopEntries.heuristicLookup(entryOrAppId);
            return Quickshell.iconPath(e ? e.icon : entryOrAppId, "application-x-executable");
        }
        return Quickshell.iconPath(entryOrAppId.icon, "application-x-executable");
    }

    function score(e, q) {
        const name = e.name.toLowerCase();
        if (name === q) return 100;
        if (name.startsWith(q)) return 90 - name.length * 0.1;
        if (name.split(/[\s\-_.]+/).some(w => w.startsWith(q))) return 75;
        if (name.includes(q)) return 60;
        const extra = [e.genericName, ...(e.keywords || []), e.comment].join(" ").toLowerCase();
        if (extra.includes(q)) return 40;
        let i = 0;
        for (const ch of name) if (ch === q[i]) i++;
        return i === q.length ? 20 : 0;
    }

    function search(query, limit) {
        const q = query.trim().toLowerCase();
        if (!q) return [];
        return all.map(e => ({ e: e, s: score(e, q) }))
                  .filter(x => x.s > 0)
                  .sort((a, b) => b.s - a.s)
                  .slice(0, limit || 8)
                  .map(x => x.e);
    }

    function launch(entry) {
        if (!entry) return;
        Quickshell.execDetached(["uwsm", "app", "--", entry.id + ".desktop"]);
    }

    function run(command) {
        if (command.trim()) Quickshell.execDetached(["uwsm", "app", "--", "sh", "-c", command]);
    }

    // "= 2*(3+4)" style maths: digits and operators only, so eval stays safe.
    function calc(expr) {
        const e = expr.replace(/\^/g, "**").replace(/×/g, "*").replace(/÷/g, "/");
        if (!/^[\d\s+\-*/().%e]*$/.test(e) || !/\d/.test(e)) return "";
        try {
            const v = Function('"use strict"; return (' + e + ')')();
            return Number.isFinite(v) ? String(Math.round(v * 1e10) / 1e10) : "";
        } catch (err) {
            return "";
        }
    }
}
