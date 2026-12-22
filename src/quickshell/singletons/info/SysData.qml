pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "../../"
import "SysDataModel.js" as Model

Item {
    id: root

    property int cpu: 0
    property int ramPercent: 0
    property real ramGb: 0.0
    property int temp: 0
    property real netRx: 0
    property real netTx: 0
    property int diskPercent: 0
    property real diskGb: 0.0
    property real diskTotalGb: 0.0

    property int subscribers: 0
    readonly property bool wanted: subscribers > 0 || prewarmTimer.running
    readonly property bool onBattery: UPower.displayDevice.ready && UPower.displayDevice.state === UPowerDeviceState.Discharging
    readonly property int streamInterval: onBattery ? 4 : 2

    function subscribe() { root.subscribers++; }
    function unsubscribe() { root.subscribers = Math.max(0, root.subscribers - 1); }

    function prewarm() {
        if (root.subscribers === 0) prewarmTimer.restart();
    }

    function formatBytes(bytes) { return Model.formatBytes(bytes); }
    function formatGb(gb) { return Model.formatGb(gb); }

    function applyUsage(line) {
        const sample = Model.decode(line);
        if (!sample) return;
        for (const field of Object.keys(sample)) root[field] = sample[field];
    }

    onWantedChanged: {
        if (!wanted) {
            restartTimer.stop();
            streamProc.running = false;
        } else if (!streamProc.running) {
            streamProc.running = true;
        }
    }

    onStreamIntervalChanged: {
        if (root.wanted && streamProc.running) {
            streamProc.running = false;
            restartTimer.restart();
        }
    }

    Timer {
        id: prewarmTimer
        interval: 5000
        repeat: false
    }

    Timer {
        id: restartTimer
        interval: 1000
        repeat: false
        onTriggered: if (root.wanted && !streamProc.running) streamProc.running = true
    }

    Process {
        id: streamProc
        running: false
        command: ["bash", Caching.qsDir + "/watchers/sys_fetcher.sh", "--stream", String(root.streamInterval)]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => { if (root.wanted) root.applyUsage(data); }
        }
        onExited: if (root.wanted) restartTimer.restart()
    }
}
