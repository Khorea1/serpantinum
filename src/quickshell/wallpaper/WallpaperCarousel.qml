import QtQuick
import Quickshell
import Quickshell.Io
import "../"
import "CarouselPolicy.js" as Policy

Item {
    id: root
    visible: false

    readonly property bool enabledByConfig: Config.dataReady && Config.getSetting("wallpaperCarousel.enabled", false) === true
    readonly property int intervalSeconds: Policy.interval(Config.getSetting("wallpaperCarousel.interval", 1800))
    readonly property bool includeVideos: Config.getSetting("wallpaperCarousel.includeVideos", false) === true
    readonly property string directory: Config.getSetting("wallpaperDir", "") || Config.getSetting("wallpaper_dir", "") || Quickshell.env("WALLPAPER_DIR") || (Quickshell.env("HOME") + "/Pictures/Wallpapers")
    property var states: Object.create(null)
    property var snapshot: []
    property int generation: 0
    property int scanGeneration: -1
    property var files: null
    property bool initialized: false

    function screenNames() {
        let names = [];
        for (let i = 0; i < Quickshell.screens.length; i++) {
            let screen = Quickshell.screens[i];
            if (screen && screen.name) names.push(screen.name);
        }
        return names;
    }

    function busy(output) {
        return (Wallpaper.activeRequest && Wallpaper.activeRequest.output === output) ||
            Wallpaper.pending.some(request => request.output === output);
    }

    function reset() {
        generation++;
        states = Object.create(null);
        if (!initialized) return;
        syncScreens();
        schedule();
    }

    function syncScreens() {
        if (!enabledByConfig) return;
        states = Policy.sync(states, screenNames(), Wallpaper.screenWallpaperPaths, Date.now(), intervalSeconds * 1000);
    }

    function schedule() {
        tick.stop();
        if (!initialized || !enabledByConfig || lister.running) return;
        syncScreens();
        if (!Object.keys(states).length) return;
        tick.interval = Policy.nextDelay(states, Date.now());
        tick.start();
    }

    function advance() {
        if (!enabledByConfig || lister.running) return;
        syncScreens();
        let now = Date.now();
        let due = Object.keys(states).filter(name => states[name].due <= now);
        snapshot = [];
        for (let output of due) {
            if (busy(output)) {
                states = Policy.defer(states, output, now, 1000);
                continue;
            }
            snapshot.push({ output: output, revision: Wallpaper.revisionFor(output) });
            // Empty directories and failed scans retry at the normal interval.
            states = Policy.defer(states, output, now, intervalSeconds * 1000);
        }
        if (!snapshot.length) { schedule(); return; }
        scanGeneration = generation;
        files = null;
        lister.command = ["python3", Caching.serpantinumDir + "/scripts/wallpaper/carousel_files.py", "--", directory];
        if (includeVideos) lister.command = ["python3", Caching.serpantinumDir + "/scripts/wallpaper/carousel_files.py", "--videos", "--", directory];
        lister.running = true;
    }

    function completeScan(exitCode) {
        if (exitCode === 0 && enabledByConfig && scanGeneration === generation && Array.isArray(files)) {
            for (let entry of Policy.eligible(snapshot, screenNames(), output => Wallpaper.revisionFor(output), output => busy(output))) {
                let output = entry.output;
                if (!states[output]) continue;
                let current = Wallpaper.getWallpaperPath(output);
                let choice = Policy.pick(files, states[output].seen, current, Math.random());
                let next = Object.assign(Object.create(null), states);
                next[output] = { due: states[output].due, seen: choice.seen };
                states = next;
                if (choice.path) Wallpaper.requestWallpaper(output, choice.path, "fade");
            }
        }
        snapshot = [];
        files = null;
        Qt.callLater(root.schedule);
    }

    onEnabledByConfigChanged: reset()
    onIntervalSecondsChanged: reset()
    onIncludeVideosChanged: reset()
    onDirectoryChanged: reset()
    Component.onCompleted: { initialized = true; reset(); }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            // Invalidate any scan across hotplug, including disconnect/reconnect with the same name.
            root.generation++;
            root.syncScreens();
            root.schedule();
        }
    }
    Connections {
        target: Wallpaper
        function onWallpaperApplied(screenName, path, name, external, restored, transition) {
            if (!root.enabledByConfig) return;
            root.states = Policy.record(root.states, screenName, path, Date.now(), root.intervalSeconds * 1000);
            root.schedule();
        }
        function onWallpaperCleared(screenName) {
            if (!root.enabledByConfig) return;
            root.states = Policy.record(root.states, screenName, "", Date.now(), root.intervalSeconds * 1000);
            root.schedule();
        }
    }
    Timer {
        id: tick
        repeat: false
        onTriggered: root.advance()
    }
    Process {
        id: lister
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.files = JSON.parse(this.text); }
                catch (e) { root.files = null; }
            }
        }
        onExited: exitCode => root.completeScan(exitCode)
    }
}
