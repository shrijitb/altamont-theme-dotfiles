import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Io

// Living Altamont wallpaper: plays the pre-rendered loop that fits the real time of day, season and weather
// (bin/rice-wallpaper-state picks it) and never cuts between them. A change loads the new loop into the hidden
// slot, syncs it to the same moment of the 48 s loop (every loop shares cars, rotors and grass timing), then
// dissolves art-pixel by art-pixel: weather over 2 min, time of day over 10, season over 30.
// Until a first clip exists, this item stays transparent and the stand-in wallpaper underneath shows.
Item {
    id: root
    anchors.fill: parent

    property bool paused: false       // fullscreen game/video on this screen: stop decoding entirely
    property var cur: ({})            // last state applied (not "state": that is Item.state)
    property bool frontIsA: true
    property real progress: 0          // 0 = slot A visible, 1 = slot B visible
    property bool fading: false
    property string pending: ""        // clip waiting for the back slot to start playing
    property int pendingFade: 2000
    // Each art pixel covers `artScale` whole PHYSICAL screen pixels (logical size x devicePixelRatio, so a scaled
    // monitor stays crisp), the smallest scale that still fills the screen; the rest of the clip is cropped away,
    // centred. 2560x1440 -> 5, the full scene; a 1080x1920 vertical screen -> 7, a centred column of the same
    // picture (never a squashed 16:9).
    property real dpr: 1
    readonly property int gridW: 512
    readonly property int gridH: 288
    readonly property real physW: width * dpr
    readonly property real physH: height * dpr
    readonly property int artScale: Math.max(1, Math.ceil(physW / gridW), Math.ceil(physH / gridH))
    readonly property vector4d crop: {
        const w = Math.min(gridW, physW / artScale), h = Math.min(gridH, physH / artScale);
        return Qt.vector4d(Math.floor((gridW - w) / 2) / gridW, Math.floor((gridH - h) / 2) / gridH, w / gridW, h / gridH);
    }
    readonly property bool hasClip: (frontIsA ? playerA : playerB).source.toString() !== ""

    opacity: hasClip ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 2000 } }

    onPausedChanged: {
        for (const p of [playerA, playerB])
            if (p.source.toString() !== "") paused ? p.pause() : p.play();
        if (fade.running) paused ? fade.pause() : fade.resume();
    }

    function clipUrl(name) { return "file://" + (root.cur.clips_dir ?? "") + "/" + name + ".mkv"; }

    function fadeFor(prev, next) {
        if (!prev.clip) return 2000;
        if (prev.season !== next.season) return 30 * 60 * 1000;
        if (prev.key !== next.key) return 10 * 60 * 1000;
        return 2 * 60 * 1000;
    }

    function apply(next) {
        if (!next.clip || fading || pending !== "" || paused) return;            // a fade in progress finishes first
        const cur = (frontIsA ? playerA : playerB).source.toString().split("?")[0];
        const rebuilt = cur === clipUrl(next.clip) && (root.cur.rev ?? 0) !== (next.rev ?? 0);
        if (cur === clipUrl(next.clip) && !rebuilt) { root.cur = next; return; }
        pendingFade = cur === "" ? 1 : rebuilt ? 3000 : fadeFor(root.cur, next);
        const back = frontIsA ? playerB : playerA;
        root.cur = Object.assign({}, next);
        pending = next.clip;
        back.source = clipUrl(next.clip) + (rebuilt ? "?rev=" + next.rev : "");
        back.play();
    }

    // the back slot started: line it up with the front loop's moment, then dissolve
    function startFade() {
        const front = frontIsA ? playerA : playerB, back = frontIsA ? playerB : playerA;
        if (front.source.toString() !== "" && front.duration > 0) back.position = front.position;
        pending = "";
        fading = true;
        fade.from = frontIsA ? 0 : 1; fade.to = frontIsA ? 1 : 0;
        fade.duration = pendingFade;
        fade.restart();
    }

    NumberAnimation {
        id: fade
        target: root; property: "progress"
        onFinished: {
            const old = root.frontIsA ? playerA : playerB;
            root.frontIsA = !root.frontIsA;
            old.stop(); old.source = "";
            root.fading = false;
        }
    }

    // keep the two loops on the same frame while both play (long fades could drift)
    Timer {
        interval: 5000; repeat: true; running: root.fading
        onTriggered: {
            const front = root.frontIsA ? playerA : playerB, back = root.frontIsA ? playerB : playerA;
            if (front.duration > 0 && Math.abs(back.position - front.position) > 150) back.position = front.position;
        }
    }

    MediaPlayer {
        id: playerA
        loops: MediaPlayer.Infinite
        videoOutput: outA
        onPlaybackStateChanged: if (playbackState === MediaPlayer.PlayingState && root.pending !== "" && !root.frontIsA) root.startFade()
    }
    MediaPlayer {
        id: playerB
        loops: MediaPlayer.Infinite
        videoOutput: outB
        onPlaybackStateChanged: if (playbackState === MediaPlayer.PlayingState && root.pending !== "" && root.frontIsA) root.startFade()
    }
    // decoded at 1024x576 (2x the 512x288 art grid); drawn only through the dissolve shader
    VideoOutput { id: outA; width: 1024; height: 576; fillMode: VideoOutput.Stretch }
    VideoOutput { id: outB; width: 1024; height: 576; fillMode: VideoOutput.Stretch }
    ShaderEffectSource { id: texA; sourceItem: outA; hideSource: true; smooth: false; live: true }
    ShaderEffectSource { id: texB; sourceItem: outB; hideSource: true; smooth: false; live: true }

    ShaderEffect {
        anchors.fill: parent
        property var srcA: texA
        property var srcB: texB
        property real progress: root.progress
        property vector2d grid: Qt.vector2d(root.gridW, root.gridH)
        property vector4d crop: root.crop
        fragmentShader: Qt.resolvedUrl("../shaders/dissolve.frag.qsb")
    }

    // ---------- state ----------
    Process {
        id: stateProc
        command: [Quickshell.env("HOME") + "/.local/bin/rice-wallpaper-state"]
        stdout: StdioCollector { onStreamFinished: { try { root.apply(JSON.parse(text)); } catch (e) {} } }
    }
    Timer { interval: 60000; repeat: true; running: true; triggeredOnStart: true; onTriggered: stateProc.running = true }

    function describe() {
        return JSON.stringify({ clip: root.cur.clip ?? "", want: root.cur.want ?? "", fading: root.fading,
                                progress: Math.round(root.progress * 100) / 100, frontIsA: root.frontIsA,
                                paused: root.paused, scale: root.artScale, phys: [Math.round(root.physW), Math.round(root.physH)],
                                art: [root.crop.z * root.gridW, root.crop.w * root.gridH].map(v => Math.round(v * 100) / 100),
                                crop: [root.crop.x, root.crop.y, root.crop.z, root.crop.w].map(v => Math.round(v * 1000) / 1000),
                                playing: (root.frontIsA ? playerA : playerB).playbackState === MediaPlayer.PlayingState });
    }
    function refresh() { stateProc.running = true; }
}
