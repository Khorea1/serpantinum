pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"
import "SwayTree.js" as Model

Item {
    id: root
    readonly property bool isSway: SystemInfo.desktopEnv.toLowerCase().indexOf("sway") !== -1
    property int subscribers: 0
    readonly property bool wanted: isSway && subscribers > 0
    property var state: Model.emptyState()
    readonly property var windows: state.windows
    readonly property bool ready: state.ready
    property bool refreshPending: false

    function activeIndexFor(output) { return output ? Model.outputFor(state, output).activeIndex : state.activeIndex; }
    function occupiedFor(output) { return Model.outputFor(state, output).occupied; }
    function maxIndexFor(output) { return Model.outputFor(state, output).maxIndex; }
    function workspaceBusyFor(output) { return !!Model.outputFor(state, output).busy; }
    function subscribe() { subscribers++; }
    function unsubscribe() { subscribers = Math.max(0, subscribers - 1); }
    function requestRefresh() {
        refreshPending = true;
        if (!snapshot.running && !refreshTimer.running) refreshTimer.start();
    }

    onWantedChanged: {
        retryTimer.stop();
        refreshTimer.stop();
        state = Model.emptyState();
        refreshPending = false;
        snapshot.running = false;
        events.running = wanted;
    }

    Process {
        id: events
        command: ["swaymsg", "-r", "-m", "-t", "subscribe", "[\"window\",\"workspace\",\"output\"]"]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                if (!root.wanted) return;
                try {
                    let event = JSON.parse(data);
                    if (event.change || event.success) root.requestRefresh();
                } catch (e) { console.warn("Invalid Sway event:", e); }
            }
        }
        onExited: {
            if (root.wanted) {
                root.state = Model.emptyState();
                snapshot.running = false;
                retryTimer.restart();
            }
        }
    }

    Process {
        id: snapshot
        command: ["swaymsg", "-r", "-t", "get_tree"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.wanted || !events.running || !this.text.trim()) return;
                try {
                    let tree = JSON.parse(this.text);
                    if (tree.type === "root") root.state = Model.fromTree(tree);
                } catch (e) { console.warn("Invalid Sway tree:", e); }
            }
        }
        onExited: exitCode => {
            if (!root.wanted) return;
            if (exitCode !== 0) {
                root.state = Model.emptyState();
                retryTimer.restart();
            } else if (root.refreshPending) refreshTimer.restart();
        }
    }

    Timer {
        id: refreshTimer
        interval: 30
        onTriggered: {
            if (!root.wanted || snapshot.running) return;
            root.refreshPending = false;
            snapshot.running = true;
        }
    }
    Timer {
        id: retryTimer
        interval: 1000
        onTriggered: {
            if (!root.wanted) return;
            if (!events.running) events.running = true;
            root.requestRefresh();
        }
    }
}
