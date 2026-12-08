pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"
import "NiriWorkspaceState.js" as Model

Item {
    id: root

    readonly property bool isNiri: SystemInfo.desktopEnv.toLowerCase().indexOf("niri") !== -1
    property int subscribers: 0
    readonly property bool wanted: isNiri && subscribers > 0
    property var state: Model.emptyState()
    readonly property var summary: Model.summarize(state)
    readonly property bool ready: state.workspacesReady && state.windowsReady
    readonly property bool keyboardReady: state.keyboardReady
    readonly property string shortKeyboardLayout: {
        let layout = state.keyboardLayouts[state.keyboardIndex];
        return layout ? String(layout).substring(0, 2).toUpperCase() : "US";
    }

    function activeIndexFor(output) { return Model.outputFor(root.summary, output).activeIndex; }
    function occupiedFor(output) { return Model.outputFor(root.summary, output).occupied; }
    function maxIndexFor(output) { return Model.outputFor(root.summary, output).maxIndex; }

    function subscribe() { root.subscribers++; }
    function unsubscribe() { root.subscribers = Math.max(0, root.subscribers - 1); }

    onWantedChanged: {
        restartTimer.stop();
        root.state = Model.emptyState();
        eventStream.running = root.wanted;
    }

    Process {
        id: eventStream
        running: false
        command: ["niri", "msg", "--json", "event-stream"]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                if (!root.wanted) return;
                try {
                    let next = Model.reduce(root.state, JSON.parse(data));
                    if (next !== root.state) root.state = next;
                } catch (e) {}
            }
        }
        onExited: {
            if (root.wanted) {
                root.state = Model.emptyState();
                restartTimer.restart();
            }
        }
    }

    Timer {
        id: restartTimer
        interval: 1000
        repeat: false
        onTriggered: {
            if (root.wanted && !eventStream.running) eventStream.running = true;
        }
    }
}
