pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"

Item {
    id: root

    property int barCount: 64
    readonly property var emptyLevels: {
        let arr = [];
        for (let i = 0; i < barCount; i++) arr.push(0.0);
        return Object.freeze(arr);
    }
    property var barLevels: emptyLevels
    property int activeConsumers: 0
    property bool isPlaying: MprisController.isPlaying || Audio.hasActiveStream
    property bool isDecaying: false
    property bool hasActiveAudio: false
    // A backend is chosen at the beginning of each demand cycle. On native
    // process failure, retry with Cava until all consumers become idle.
    readonly property bool nativeRequested: Config.getSetting("general.nativeVisualizer", false) === true
    property bool demandPrepared: false
    property bool nativeAttempt: false
    property bool nativeFailed: false
    readonly property bool usingNative: nativeAttempt && !nativeFailed
    property bool isRestarting: false
    property int consecutiveCrashes: 0
    readonly property bool hasDemand: activeConsumers > 0 && (isPlaying || isDecaying)
    property bool processEnabled: hasDemand && demandPrepared && !isRestarting && consecutiveCrashes < 5

    function registerConsumer() {
        activeConsumers++;
    }

    function unregisterConsumer() {
        activeConsumers = Math.max(0, activeConsumers - 1);
    }

    function resetBars() {
        root.barLevels = root.emptyLevels;
    }

    function restartCava() {
        if (!processEnabled || consecutiveCrashes >= 5) return;
        // Disable the process before changing the retry count. The fifth failure
        // leaves it stopped until demand ends, rather than scheduling another retry.
        isRestarting = true;
        consecutiveCrashes++;
        if (consecutiveCrashes < 5) restartTimer.restart();
        else isRestarting = false;
    }

    function handleSpectrumExit() {
        if (!processEnabled) return;
        if (usingNative) {
            isRestarting = true;
            nativeFailed = true;
            restartTimer.restart();
        } else restartCava();
    }

    function parseNativeFrame(line) {
        let frame;
        try { frame = JSON.parse(line); } catch (e) { return null; }
        if (!Array.isArray(frame) || frame.length !== barCount ||
            frame.some(v => typeof v !== "number" || !isFinite(v) || v < 0 || v > 1)) return null;
        return frame;
    }

    onActiveConsumersChanged: {
        if (activeConsumers === 0) {
            root.isDecaying = false;
            decayTimer.stop();
        }
    }

    onIsPlayingChanged: {
        if (isPlaying) {
            root.isDecaying = false;
            decayTimer.stop();
        } else if (activeConsumers > 0) {
            root.isDecaying = true;
            decayTimer.restart();
        } else {
            root.isDecaying = false;
            decayTimer.stop();
            resetBars();
        }
    }

    onHasDemandChanged: {
        if (hasDemand) {
            nativeAttempt = nativeRequested;
            nativeFailed = false;
            demandPrepared = true;
        } else {
            demandPrepared = false;
            restartTimer.stop();
            root.isRestarting = false;
            root.consecutiveCrashes = 0;
            nativeAttempt = false;
            nativeFailed = false;
        }
    }

    onProcessEnabledChanged: {
        if (!processEnabled) {
            root.hasActiveAudio = false;
            dataWatchdog.stop();
            resetBars();
        }
    }

    Timer {
        id: decayTimer
        interval: 1200
        repeat: false
        onTriggered: root.isDecaying = false
    }

    Timer {
        id: restartTimer
        interval: 500
        repeat: false
        onTriggered: root.isRestarting = false
    }

    Timer {
        id: dataWatchdog
        interval: 2500
        running: cavaProcess.running && root.isPlaying && !root.usingNative
        repeat: false
        onTriggered: root.restartCava()
    }

    Process {
        id: cavaProcess
        running: root.processEnabled
        onExited: root.handleSpectrumExit()
        command: root.usingNative ? ["bash", "-c", "exec serpantinum-audio visualizer --bars \"$1\" --framerate 60 --sensitivity 150", "visualizer", String(root.barCount)] : [
            "bash", "-c",
            "exec cava -p <(printf '[general]\\nbars = %d\\nframerate = 60\\nsensitivity = 150\\n[output]\\nmethod = raw\\nraw_target = /dev/stdout\\ndata_format = ascii\\nascii_max_range = 1000\\nbar_delimiter = 59\\n' " + root.barCount + ")"
        ]
        stdout: SplitParser {
            onRead: data => {
                if (!root.processEnabled) return;
                let str = data.trim();
                if (str.length === 0) return;
                if (root.usingNative) {
                    // Native visualizer intentionally sleeps on silent or unchanged
                    // frames. Do not treat a lack of new data as a crash.
                    let frame = root.parseNativeFrame(str);
                    if (frame === null) return;
                    root.hasActiveAudio = frame.some(v => v > 0);
                    root.barLevels = root.hasActiveAudio ? frame : root.emptyLevels;
                    return;
                }
                root.consecutiveCrashes = 0;
                dataWatchdog.restart();

                let hasAudio = /[1-9]/.test(str);
                if (!hasAudio) {
                    if (root.hasActiveAudio) {
                        root.hasActiveAudio = false;
                        root.resetBars();
                    }
                    return;
                }

                root.hasActiveAudio = true;

                let parts = str.split(";");
                let count = Math.min(parts.length, root.barCount);
                let newLevels = new Array(root.barCount);
                for (let i = 0; i < root.barCount; i++) {
                    let val = i < count ? (parseInt(parts[i]) || 0) : 0;
                    newLevels[i] = Math.max(0.0, Math.min(1.0, val / 1000.0));
                }
                root.barLevels = newLevels;
            }
        }
    }
}
