//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.bar
import qs.launcher
import qs.notifications
import qs.osd
import qs.menus
import qs.services
import qs.wallpaper
import qs.home

ShellRoot {
    id: shell

    Variants {
        id: walls
        model: Quickshell.screens
        // `visible` covers the home tile's fade-out, so the windows come back after the cards are gone
        Wallpaper { raised: homes.instances.some(h => h.screen === screen && h.visible) }
    }

    Variants {
        id: bars
        model: Quickshell.screens
        Bar {}
    }

    // home tile: opens after 10 min idle (any input hides it), Super+H to summon
    Variants {
        id: homes
        model: Quickshell.screens
        Home {}
    }

    Launcher { id: launcher }
    Popups {}
    Osd {}
    PowerMenu { id: powerMenu }

    // Keep the screen awake while media plays (video/games already inhibit on their own).
    IdleInhibitor {
        enabled: Visualizer.playing
        window: bars.instances.length ? bars.instances[0] : null
    }

    IpcHandler {
        target: "bar"
        function toggleCalendar(): void {
            for (const b of bars.instances) b.calendarOpen = !b.calendarOpen;
        }
        function ping(): string { return "pong"; }
        function levels(): string { return JSON.stringify(Visualizer.levels) + " playing=" + Visualizer.playing + " avail=" + Visualizer.available + " linger=" + Visualizer.linger; }
        function shuffle(step: int): void { for (const b of bars.instances) b.shuffle(step); }
        function card(): string { return bars.instances.length ? bars.instances[0].cards[bars.instances[0].cardIndex].pageName : ""; }
    }

    IpcHandler {
        target: "wallpaper"
        function state(): string { return walls.instances.length ? walls.instances[0].loop.describe() : "{}"; }
        function refresh(): void { for (const w of walls.instances) w.loop.refresh(); }
        function screens(): string {
            return JSON.stringify(walls.instances.map(w => Object.assign({ screen: w.screen.name }, JSON.parse(w.loop.describe()))));
        }
    }

    IpcHandler {
        target: "notifications"
        function toggleCenter(): void { for (const b of bars.instances) b.centerOpen = !b.centerOpen; }
        function count(): int { return Notifs.count; }
        function popups(): int { return Notifs.popups.length; }
        function dnd(on: bool): void { Notifs.dnd = on; }
        function clear(): void { Notifs.clearAll(); }
    }

    IpcHandler {
        target: "quicksettings"
        function toggle(): void { for (const b of bars.instances) b.qsOpen = !b.qsOpen; }
        function isOpen(): bool { return bars.instances.length > 0 && bars.instances[0].qsOpen; }
        function power(): string { return Power.profile; }
        function theme(): string { return ThemeMode.mode; }
        function recording(): bool { return Recorder.recording; }
        function cyclePower(): void { Power.cycle(); }
        function cycleTheme(): void { ThemeMode.cycle(); }
        function toggleRecording(): void { Recorder.toggle(); }
    }

    IpcHandler {
        target: "home"
        function toggle(): void {
            const h = homes.instances.find(i => Hyprland.focusedMonitor && i.screen.name === Hyprland.focusedMonitor.name) ?? homes.instances[0];
            if (h) h.toggle();
        }
        function shown(): string { return homes.instances.map(h => h.screen.name + ":" + h.shown).join(","); }
        function state(): string {
            return JSON.stringify(homes.instances.map(h => ({ screen: h.screen.name, shown: h.shown, summoned: h.summoned,
                                                             idleShown: h.idleShown, blockedBy: h.blockedBy,
                                                             scrim: h.summoned && h.fullscreenHere })));
        }
        // checks only: stand-ins for 10 min without input / a key press or mouse move
        function simulateIdle(): void { for (const h of homes.instances) h.simulateIdle(); }
        function simulateInput(): void { for (const h of homes.instances) h.wake(); }
        function reset(): void { for (const h of homes.instances) h.dismiss(); }
        function exceptions(classes: string): string {
            const h = homes.instances[0];
            return classes.split(",").map(c => h ? h.isException(c) : false).join(",");
        }
    }

    IpcHandler {
        target: "power"
        function toggle(): void { powerMenu.toggle(); }
        function isOpen(): bool { return powerMenu.open; }
    }

    IpcHandler {
        target: "launcher"
        function toggle(): void { launcher.toggle(); }
        function open(): void { launcher.show(); }
        function clipboard(): void { launcher.showMode("clip"); }
        function emoji(): void { launcher.showMode("emoji"); }
        function windows(): void { launcher.showMode("windows"); }
        function emojiSearch(q: string): string { return Emoji.search(q, 5).map(e => e.char + " " + e.name).join(", "); }
        function clipCount(): int { Clipboard.refresh(); return Clipboard.entries.length; }
        function close(): void { launcher.close(); }
        function isOpen(): bool { return launcher.open; }
        function search(q: string): string { return Apps.search(q, 5).map(e => e.name).join(", "); }
        function calc(expr: string): string { return Apps.calc(expr); }
    }
}
