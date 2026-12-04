import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import qs
import qs.components
import qs.services

// Super-tap launcher: search, open-window "taskbar" row, pinned apps.
// Prefixes: "=" maths, ">" run a command, ":" emoji, "cb " clipboard.
// Also opened straight into a mode: clipboard (Super+V), emoji (Super+.), windows (Super+Tab).
PanelWindow {
    id: root
    property bool open: false

    screen: Quickshell.screens.find(s => Hyprland.focusedMonitor && s.name === Hyprland.focusedMonitor.name) ?? Quickshell.screens[0]
    visible: open
    WlrLayershell.namespace: "rice-launcher"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore
    anchors { top: true; bottom: true; left: true; right: true }
    color: Qt.rgba(0, 0, 0, 0.12)        // faint dim, below the blur threshold

    property string query: ""
    property int selected: 0
    property string forced: ""        // "clip" | "emoji" | "windows" when opened directly into a mode
    readonly property string mode: forced !== "" ? forced
        : query.startsWith("=") ? "calc" : query.startsWith(">") ? "run"
        : query.startsWith(":") ? "emoji" : query.startsWith("cb ") ? "clip" : "apps"
    readonly property string filter: forced !== "" ? query
        : mode === "emoji" ? query.slice(1) : mode === "clip" ? query.slice(3) : query
    readonly property var results: mode === "apps" ? Apps.search(query, 8) : []
    readonly property bool listMode: mode === "clip" || mode === "emoji" || mode === "windows"
    // generic rows for list modes: { title, sub, glyph, icon, act }
    readonly property var items: {
        const f = filter.trim().toLowerCase();
        if (mode === "clip")
            return Clipboard.entries.filter(e => !f || e.preview.toLowerCase().includes(f)).slice(0, 9)
                .map(e => ({ title: e.image ? "Image" : e.preview.replace(/\s+/g, " ").slice(0, 120),
                             sub: e.image ? e.preview : "", glyph: e.image ? Icons.screenshot : "", icon: "",
                             act: () => Clipboard.copy(e) }));
        if (mode === "emoji")
            return Emoji.search(f, 9).map(e => ({ title: e.name, sub: "", glyph: e.char, icon: "",
                                                  act: () => Emoji.insert(e.char) }));
        if (mode === "windows")
            return windows.filter(w => !f || (w.title + " " + w.appId).toLowerCase().includes(f)).slice(0, 9)
                .map(w => ({ title: w.title, sub: w.appId, glyph: "", icon: Apps.icon(w.appId),
                             act: () => w.activate() }));
        return [];
    }
    readonly property string calcResult: mode === "calc" ? Apps.calc(query.slice(1)) : ""
    readonly property var windows: ToplevelManager.toplevels.values

    function toggle() { open ? close() : show(); }
    function show() { forced = ""; query = ""; selected = 0; open = true; input.forceActiveFocus(); }
    function showMode(m) {
        if (open && forced === m) { close(); return; }
        if (m === "clip") Clipboard.refresh();
        forced = m; query = ""; selected = m === "windows" ? 1 : 0; open = true; input.forceActiveFocus();
    }
    function close() { open = false; }

    function activate() {
        if (listMode) {
            const it = items[Math.min(selected, items.length - 1)];
            close();
            if (it) it.act();
            return;
        }
        if (mode === "calc") { if (calcResult) Quickshell.clipboardText = calcResult; close(); return; }
        if (mode === "run") { Apps.run(query.slice(1)); close(); return; }
        if (results.length) { Apps.launch(results[Math.min(selected, results.length - 1)]); close(); }
    }

    onOpenChanged: if (open) input.forceActiveFocus()

    MouseArea { anchors.fill: parent; onClicked: root.close() }

    Glass {
        id: card
        width: 680
        height: col.implicitHeight + 36
        anchors.horizontalCenter: parent.horizontalCenter
        // Centred on the screen's vertical midpoint using the resting (empty-search) height, so the
        // search field stays put while results grow and shrink beneath it.
        property real restHeight: 0
        onHeightChanged: if (root.query.length === 0 && root.forced === "") restHeight = height
        y: Math.round((parent.height - (restHeight || height)) / 2)
        radius: 24
        scale: root.open ? 1 : 0.97
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

        MouseArea { anchors.fill: parent }   // swallow clicks so they don't close

        ColumnLayout {
            id: col
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 18 }
            spacing: 14

            // ---- search ----
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                Glyph { text: Icons.search; color: Theme.textMuted; font.pixelSize: 20 }
                TextInput {
                    id: input
                    Layout.fillWidth: true
                    text: root.query
                    onTextChanged: { root.query = text; root.selected = 0; }
                    color: Theme.text
                    font.family: Theme.fontUi
                    font.pixelSize: 20
                    selectionColor: Theme.highlight
                    selectedTextColor: Theme.highlightText
                    focus: true
                    Keys.onEscapePressed: root.close()
                    Keys.onReturnPressed: root.activate()
                    Keys.onEnterPressed: root.activate()
                    Keys.onDownPressed: root.selected = Math.min(root.selected + 1, Math.max(0, (root.listMode ? root.items.length : root.results.length) - 1))
                    Keys.onTabPressed: root.selected = (root.selected + 1) % Math.max(1, root.listMode ? root.items.length : root.results.length)
                    Keys.onUpPressed: root.selected = Math.max(root.selected - 1, 0)
                    Label {
                        visible: !input.text
                        text: root.mode === "clip" ? "Search clipboard history"
                            : root.mode === "emoji" ? "Search emoji"
                            : root.mode === "windows" ? "Switch to window"
                            : "Search apps   ·   = maths   ·   > run   ·   : emoji"
                        color: Theme.textMuted
                        font.pixelSize: 18
                    }
                }
            }
            Rectangle { Layout.fillWidth: true; implicitHeight: 1; color: Theme.hairline }

            // ---- list modes: clipboard / emoji / windows ----
            ColumnLayout {
                visible: root.listMode
                Layout.fillWidth: true
                spacing: 2
                Repeater {
                    model: root.items
                    delegate: Rectangle {
                        id: item
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        implicitHeight: 44
                        radius: Theme.radiusSmall
                        color: index === root.selected ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                             : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, itemArea.containsMouse ? 0.06 : 0)
                        RowLayout {
                            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                            spacing: 12
                            Text {
                                visible: item.modelData.glyph !== ""
                                text: item.modelData.glyph
                                font.family: root.mode === "emoji" ? "Noto Color Emoji" : Theme.fontIcon
                                font.pixelSize: root.mode === "emoji" ? 22 : 18
                                color: Theme.textMuted
                                Layout.preferredWidth: 28
                                horizontalAlignment: Text.AlignHCenter
                            }
                            IconImage { visible: item.modelData.icon !== ""; implicitSize: 24; source: item.modelData.icon }
                            ColumnLayout {
                                spacing: 0
                                Layout.fillWidth: true
                                Label { text: item.modelData.title; Layout.fillWidth: true; font.pixelSize: 13 }
                                Label { text: item.modelData.sub; visible: text.length > 0; color: Theme.textMuted; font.pixelSize: 11; Layout.fillWidth: true }
                            }
                        }
                        MouseArea {
                            id: itemArea
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: { root.selected = item.index; root.activate(); }
                        }
                    }
                }
                Label {
                    visible: root.items.length === 0
                    text: root.mode === "clip" ? "Clipboard history is empty" : "Nothing matches"
                    color: Theme.textMuted
                }
            }

            // ---- calc / run line ----
            Label {
                visible: root.mode === "calc" || root.mode === "run"
                Layout.fillWidth: true
                text: root.mode === "calc" ? (root.calcResult ? "= " + root.calcResult + "      ↵ copy" : "…")
                                           : "Run:  " + root.query.slice(1) + "      ↵"
                font.pixelSize: 18
                color: root.mode === "calc" ? Theme.text : Theme.textMuted
            }

            // ---- results ----
            ColumnLayout {
                visible: root.mode === "apps" && root.query.length > 0
                Layout.fillWidth: true
                spacing: 2
                Repeater {
                    model: root.results
                    delegate: Rectangle {
                        id: row
                        required property var modelData
                        required property int index
                        Layout.fillWidth: true
                        implicitHeight: 46
                        radius: Theme.radiusSmall
                        color: index === root.selected ? Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.22)
                             : Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, rowArea.containsMouse ? 0.06 : 0)
                        RowLayout {
                            anchors { fill: parent; leftMargin: 12; rightMargin: 12 }
                            spacing: 12
                            IconImage { implicitSize: 26; source: Apps.icon(row.modelData) }
                            ColumnLayout {
                                spacing: 0
                                Layout.fillWidth: true
                                Label { text: row.modelData.name; Layout.fillWidth: true; font.pixelSize: 14 }
                                Label {
                                    text: row.modelData.genericName || row.modelData.comment || ""
                                    visible: text.length > 0
                                    color: Theme.textMuted; font.pixelSize: 11; Layout.fillWidth: true
                                }
                            }
                        }
                        MouseArea {
                            id: rowArea
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: { Apps.launch(row.modelData); root.close(); }
                        }
                    }
                }
                Label {
                    visible: root.results.length === 0
                    text: "No apps match"
                    color: Theme.textMuted
                }
            }

            // ---- taskbar: open windows ----
            ColumnLayout {
                visible: root.mode === "apps" && root.query.length === 0 && root.windows.length > 0
                Layout.fillWidth: true
                spacing: 8
                Label { text: "Open"; color: Theme.textMuted; font.pixelSize: 11 }
                Flow {
                    Layout.fillWidth: true
                    spacing: 8
                    Repeater {
                        model: root.windows
                        delegate: Rectangle {
                            id: chip
                            required property var modelData
                            width: Math.min(220, chipRow.implicitWidth + 20)
                            height: 38
                            radius: 19
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, chipArea.containsMouse ? 0.12 : 0.06)
                            border.width: chip.modelData.activated ? 1 : 0
                            border.color: Theme.accent
                            MouseArea {
                                id: chipArea
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                onClicked: mouse => {
                                    if (mouse.button === Qt.MiddleButton) chip.modelData.close();
                                    else { chip.modelData.activate(); root.close(); }
                                }
                            }
                            RowLayout {
                                id: chipRow
                                anchors { verticalCenter: parent.verticalCenter; left: parent.left; leftMargin: 10 }
                                spacing: 8
                                IconImage { implicitSize: 20; source: Apps.icon(chip.modelData.appId) }
                                Label { text: chip.modelData.title; Layout.maximumWidth: 130; font.pixelSize: 12 }
                                IconButton {
                                    glyph: Icons.close; size: 22
                                    tint: Theme.textMuted
                                    onClicked: chip.modelData.close()
                                }
                            }
                        }
                    }
                }
            }

            // ---- pinned ----
            ColumnLayout {
                visible: root.mode === "apps" && root.query.length === 0
                Layout.fillWidth: true
                spacing: 8
                Label { text: "Pinned"; color: Theme.textMuted; font.pixelSize: 11 }
                RowLayout {
                    spacing: 10
                    Repeater {
                        model: Apps.pinned
                        delegate: Rectangle {
                            id: pin
                            required property var modelData
                            implicitWidth: 84; implicitHeight: 84
                            radius: Theme.radius
                            color: Qt.rgba(Theme.text.r, Theme.text.g, Theme.text.b, pinArea.containsMouse ? 0.10 : 0.04)
                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 6
                                IconImage { Layout.alignment: Qt.AlignHCenter; implicitSize: 36; source: Apps.icon(pin.modelData) }
                                Label {
                                    Layout.alignment: Qt.AlignHCenter
                                    Layout.maximumWidth: 76
                                    text: pin.modelData.name
                                    font.pixelSize: 11
                                    horizontalAlignment: Text.AlignHCenter
                                }
                            }
                            MouseArea {
                                id: pinArea
                                anchors.fill: parent
                                hoverEnabled: true
                                onClicked: { Apps.launch(pin.modelData); root.close(); }
                            }
                        }
                    }
                }
            }
        }
    }
}
