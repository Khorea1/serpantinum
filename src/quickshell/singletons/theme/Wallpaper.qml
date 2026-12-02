pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"
import "WallpaperQueue.js" as Queue

Item {
    id: root

    signal wallpaperChanged(string screenName, string path, var transition)
    signal wallpaperApplied(string screenName, string path, string name, bool external, bool restored, var transition)
    signal playbackChanged(string screenName, string state)
    signal wallpaperCleared(string screenName)

    property var screenWallpapers: ({})
    property var screenWallpaperPaths: ({})
    property var screenAwwwActive: ({})

    readonly property string backend: Config.getSetting("wallpaperBackend", "qml")

    readonly property bool anyAwwwActive: {
        if (backend !== "awww") return false;
        let keys = Object.keys(screenAwwwActive);
        for (let i = 0; i < keys.length; i++) {
            if (screenAwwwActive[keys[i]]) return true;
        }
        return false;
    }

    function _awwwTransition(t: string): string {
        if (!t) return "fade";
        switch (t.toLowerCase()) {
            case "none": return "none";
            case "simple": return "simple";
            case "fade": return "fade";
            case "wipe": return "wipe";
            case "wave": return "wave";
            case "grow": return "grow";
            case "random": return "random";
            default: return "fade";
        }
    }

    readonly property string stateScript: Caching.serpantinumDir + "/scripts/wallpaper/wallpaper_state.py"
    property var pending: []
    property var activeRequest: null
    property var result: null
    property var requestRevisions: ({})
    property bool ready: false
    Component.onCompleted: ready = true

    function enqueue(request) {
        let revisions = Object.assign({}, requestRevisions);
        revisions[request.output] = revisionFor(request.output) + 1;
        requestRevisions = revisions;
        pending = Queue.enqueue(pending, request);
        startNext();
    }

    function startNext() {
        if (activeRequest || pending.length === 0) return;
        let request = pending[0];
        pending = pending.slice(1);
        if (Queue.targetNames(Quickshell.screens, request.output).length === 0) {
            Qt.callLater(startNext);
            return;
        }
        activeRequest = request;
        result = null;
        let args = ["python3", stateScript, request.action, Caching.getCacheDir("wallpaper"), request.output];
        if (request.action !== "clear") {
            args.push("--path=" + request.path, "--backend=" + (backend === "awww" ? "awww" : "qml"),
                "--transition=" + _awwwTransition(typeof request.transition === "string" ? request.transition : "fade"));
        }
        wallpaperProcess.command = args;
        wallpaperProcess.running = true;
    }

    function publish(request, data) {
        if (Queue.targetNames(Quickshell.screens, request.output).length === 0) return;
        let wp = Object.assign({}, screenWallpapers);
        let paths = Object.assign({}, screenWallpaperPaths);
        let aw = Object.assign({}, screenAwwwActive);
        if (request.action === "clear") {
            delete wp[request.output];
            delete paths[request.output];
            delete aw[request.output];
            screenWallpapers = wp;
            screenWallpaperPaths = paths;
            screenAwwwActive = aw;
            wallpaperCleared(request.output);
            return;
        }
        wp[request.output] = data.name;
        paths[request.output] = data.path;
        aw[request.output] = data.external === true && backend === "awww";
        screenWallpapers = wp;
        screenWallpaperPaths = paths;
        screenAwwwActive = aw;
        wallpaperApplied(request.output, data.path, data.name, aw[request.output], request.action === "restore", request.transition);
        wallpaperChanged(request.output, data.path, request.transition);
        if (data.video && data.snapshot) Matugen.generate(Caching.getCacheDir("wallpaper") + "/current_wallpaper_" + request.output + ".png", undefined, undefined, true);
        else if (!data.video && request.action !== "restore") Matugen.generate(data.path);
    }

    Process {
        id: wallpaperProcess
        stdout: StdioCollector {
            id: wallpaperOut
            onStreamFinished: {
                try { root.result = JSON.parse(wallpaperOut.text); }
                catch (e) { root.result = null; }
            }
        }
        onExited: exitCode => {
            let request = root.activeRequest;
            let data = root.result;
            root.activeRequest = null;
            if (request && exitCode === 0 && data) root.publish(request, data);
            else if (request) console.warn("Wallpaper request failed for " + request.output);
            Qt.callLater(root.startNext);
        }
    }

    function requestWallpaper(screenName, path, transition) {
        if (!path) return;
        let cleanPath = String(path);
        for (let output of Queue.targetNames(Quickshell.screens, screenName)) {
            enqueue({action: "apply", output: output, path: cleanPath, transition: transition || "fade"});
        }
    }

    function setWallpaper(screenName: string, path: string, transition: string): void {
        requestWallpaper(screenName, path, transition);
    }

    function revisionFor(screenName) {
        return requestRevisions[screenName] || 0;
    }

    function restoreWallpaper(screenName, path, revision) {
        if ((activeRequest && activeRequest.output === screenName) ||
            pending.some(request => request.output === screenName)) return;
        if (screenWallpaperPaths[screenName]) {
            wallpaperApplied(screenName, screenWallpaperPaths[screenName], screenWallpapers[screenName],
                backend === "awww" && screenAwwwActive[screenName] === true, true, "none");
            return;
        }
        if (!path || revision !== revisionFor(screenName)) return;
        enqueue({action: "restore", output: screenName, path: path, transition: "none"});
    }

    onBackendChanged: {
        if (!ready) return;
        for (let output of Queue.targetNames(Quickshell.screens, "all")) {
            // Do not replace a user's queued selection with the previous image.
            if (pending.some(request => request.output === output)) continue;
            if (activeRequest && activeRequest.output === output) {
                if (activeRequest.action !== "clear") enqueue(Object.assign({}, activeRequest));
            } else if (screenWallpaperPaths[output]) {
                enqueue({action: "restore", output: output, path: screenWallpaperPaths[output], transition: "none"});
            }
        }
    }

    Connections {
        target: Quickshell
        function onScreensChanged() {
            let names = Queue.targetNames(Quickshell.screens, "all");
            let wp = Object.assign({}, root.screenWallpapers);
            let paths = Object.assign({}, root.screenWallpaperPaths);
            let aw = Object.assign({}, root.screenAwwwActive);
            for (let output of Object.keys(paths)) {
                if (names.indexOf(output) !== -1) continue;
                delete wp[output];
                delete paths[output];
                delete aw[output];
            }
            root.screenWallpapers = wp;
            root.screenWallpaperPaths = paths;
            root.screenAwwwActive = aw;
        }
    }

    function getWallpaper(screenName: string): string {
        if (!screenName || screenName === "") {
            let keys = Object.keys(root.screenWallpapers);
            return keys.length > 0 ? root.screenWallpapers[keys[0]] : "";
        }
        return root.screenWallpapers[screenName] || "";
    }

    function getWallpaperPath(screenName: string): string {
        if (!screenName || screenName === "") {
            let keys = Object.keys(root.screenWallpaperPaths);
            return keys.length > 0 ? root.screenWallpaperPaths[keys[0]] : "";
        }
        return root.screenWallpaperPaths[screenName] || "";
    }

    function setPlayback(screenName: string, state: string): void {
        root.playbackChanged(screenName, state);
    }

    function clearWallpaper(screenName: string): void {
        for (let output of Queue.targetNames(Quickshell.screens, screenName))
            enqueue({action: "clear", output: output});
    }

    IpcHandler {
        target: "wallpaper"

        function setWallpaper(screenName: string, path: string, transition: string): void {
            root.setWallpaper(screenName, path, transition);
        }

        function getWallpaper(screenName: string): string {
            return root.getWallpaper(screenName);
        }

        function getWallpaperPath(screenName: string): string {
            return root.getWallpaperPath(screenName);
        }

        function setPlayback(screenName: string, state: string): void {
            root.setPlayback(screenName, state);
        }

        function clearWallpaper(screenName: string): void {
            root.clearWallpaper(screenName);
        }
    }
}
