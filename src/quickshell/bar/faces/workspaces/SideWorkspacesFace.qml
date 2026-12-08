import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import "../../../reusables"
import "../../../"
import "../../"

Item {
    id: root

    property var module: null
    property var widget: root

    readonly property bool isCompact: module ? module.isCompact : false
    readonly property var barWindow: module ? module.barWindow : null
    readonly property bool moduleActive: module ? module.moduleActive : true

    readonly property bool isNiri: NiriState.isNiri
    readonly property bool isSway: SwayState.isSway
    readonly property string myOutput: (barWindow && barWindow.screen) ? barWindow.screen.name : ""
    readonly property int niriActiveIndex: NiriState.activeIndexFor(myOutput)
    readonly property var niriOccupiedMap: NiriState.occupiedFor(myOutput)
    readonly property int niriMaxIndex: NiriState.maxIndexFor(myOutput)
    readonly property var backend: isNiri ? NiriState : (isSway ? SwayState : null)
    property bool stateSubscribed: false
    property bool subscriptionReady: false

    function syncSubscription() {
        if (!subscriptionReady) return;
        let want = backend !== null && moduleActive;
        if (want === stateSubscribed) return;
        stateSubscribed = want;
        if (want) backend.subscribe();
        else backend.unsubscribe();
    }
    readonly property int swayActiveIndex: SwayState.activeIndexFor(myOutput)
    readonly property var swayOccupiedMap: SwayState.occupiedFor(myOutput)

    property int configRevision: 0

    Connections {
        target: (typeof Config !== "undefined") ? Config : null
        function onSettingsLoaded() { root.configRevision++; }
        function onRawSettingsChanged() { root.configRevision++; }
    }

    property string workspacesStyle: {
        let dummy = configRevision;
        if (module && module.variant) return module.variant;
        let ss = (typeof Config !== "undefined") ? Config.getSetting("sideBar", {}) : {};
        if (ss && ss.workspacesStyle) return ss.workspacesStyle;
        let bs = (typeof Config !== "undefined") ? Config.getSetting("bar", {}) : {};
        if (bs && bs.sideWorkspacesStyle) return bs.sideWorkspacesStyle;
        if (bs && bs.workspacesStyle) return bs.workspacesStyle;
        return "pills";
    }

    property int baseWorkspaceCount: {
        let dummy = configRevision;
        if (typeof Config !== "undefined" && Config.rawSettings) {
            if (Config.rawSettings.sideBar && Config.rawSettings.sideBar.workspaceCount !== undefined) {
                return Math.max(2, Math.min(10, Config.rawSettings.sideBar.workspaceCount));
            }
            if (Config.rawSettings.bar && Config.rawSettings.bar.sideWorkspaceCount !== undefined) {
                return Math.max(2, Math.min(10, Config.rawSettings.bar.sideWorkspaceCount));
            }
            if (Config.rawSettings.bar && Config.rawSettings.bar.workspaceCount !== undefined) {
                return Math.max(2, Math.min(10, Config.rawSettings.bar.workspaceCount));
            }
            if (Config.rawSettings.general && Config.rawSettings.general.workspaceCount !== undefined) {
                return Math.max(2, Math.min(10, Config.rawSettings.general.workspaceCount));
            }
            if (Config.rawSettings.workspaceCount !== undefined) {
                return Math.max(2, Math.min(10, Config.rawSettings.workspaceCount));
            }
        }
        return 8;
    }

    property int workspaceCount: Math.max(2, baseWorkspaceCount, activeIndex + 1, isNiri ? niriMaxIndex + 1 : (isSway ? SwayState.maxIndexFor(myOutput) + 1 : 0))

    property bool hideEmptyWorkspaces: {
        let dummy = configRevision;
        let ss = (typeof Config !== "undefined") ? Config.getSetting("sideBar", {}) : {};
        if (ss && ss.hideEmptyWorkspaces !== undefined) return Boolean(ss.hideEmptyWorkspaces);
        let bs = (typeof Config !== "undefined") ? Config.getSetting("bar", {}) : {};
        if (bs && bs.sideHideEmptyWorkspaces !== undefined) return Boolean(bs.sideHideEmptyWorkspaces);
        if (bs && bs.hideEmptyWorkspaces !== undefined) return Boolean(bs.hideEmptyWorkspaces);
        return false;
    }

    ListModel {
        id: workspaceListModel
    }

    function syncModel() {
        let target = workspaceCount;
        while (workspaceListModel.count < target) {
            workspaceListModel.append({ "modelData": workspaceListModel.count });
        }
        while (workspaceListModel.count > target) {
            workspaceListModel.remove(workspaceListModel.count - 1);
        }
    }

    onWorkspaceCountChanged: syncModel()

    function findRepeater(obj) {
        if (!obj) return null;
        if (obj.model !== undefined && obj.count !== undefined && typeof obj.itemAt === "function") {
            return obj;
        }
        if (obj.children) {
            for (let i = 0; i < obj.children.length; i++) {
                let res = findRepeater(obj.children[i]);
                if (res) return res;
            }
        }
        if (obj.data) {
            for (let j = 0; j < obj.data.length; j++) {
                let res = findRepeater(obj.data[j]);
                if (res) return res;
            }
        }
        return null;
    }

    function attachModel() {
        if (faceLoader.item) {
            faceLoader.item.widget = root;
            let rep = findRepeater(faceLoader.item);
            if (rep && rep.model !== workspaceListModel) {
                rep.model = workspaceListModel;
            }
        }
    }

    function s(val) {
        if (barWindow && typeof barWindow.s === "function") return barWindow.s(val);
        if (typeof Scaler !== "undefined" && typeof Scaler.s === "function") return Math.round(Scaler.s(val));
        return val;
    }

    function wsForId(id) {
        if (isNiri || isSway) return null;
        return Hyprland.workspaces.values.find(w => w.id === id) ?? null;
    }

    function isOccupied(index) {
        if (isNiri) return !!niriOccupiedMap[index];
        if (isSway) return !!swayOccupiedMap[index];
        let ws = wsForId(index + 1);
        return ws !== null && ws.toplevels && ws.toplevels.values && ws.toplevels.values.length > 0;
    }

    function isShown(index) {
        if (!hideEmptyWorkspaces) return true;
        return index === activeIndex || isOccupied(index);
    }

    function focusWorkspace(index) {
        let wsId = index + 1;
        if (isNiri) {
            Quickshell.execDetached(["niri", "msg", "action", "focus-workspace", wsId.toString()]);
        } else if (isSway) {
            Quickshell.execDetached(["swaymsg", "workspace", "number", wsId.toString()]);
        } else {
            Hyprland.dispatch("hl.dsp.focus({ workspace = " + wsId + " })");
        }
    }

    property int activeIndex: {
        let idx = -1;
        if (isNiri) {
            idx = niriActiveIndex;
        } else if (isSway) {
            idx = swayActiveIndex;
        } else {
            let monitor = Hyprland.monitors.values.find(mon => mon.name === myOutput);
            const fw = monitor ? monitor.activeWorkspace : Hyprland.focusedWorkspace;
            if (!fw) return -1;
            idx = fw.id - 1;
        }
        return idx >= 0 ? idx : -1;
    }

    Component.onCompleted: {
        subscriptionReady = true;
        syncSubscription();
        syncModel();
    }

    Component.onDestruction: {
        if (stateSubscribed && backend) backend.unsubscribe();
    }

    onBackendChanged: syncSubscription()
    onModuleActiveChanged: syncSubscription()

    property real targetHeight: (moduleActive && workspaceCount > 0 && faceLoader.item) ? faceLoader.item.implicitHeight + s(isCompact ? 18 : 22) : 0
    implicitHeight: targetHeight
    implicitWidth: parent ? parent.width : 0

    property real wheelAccumulator: 0
    Timer {
        id: wsWheelTimer
        interval: 200
        onTriggered: root.wheelAccumulator = 0
    }

    MouseArea {
        id: wsScrollArea
        anchors.fill: parent
        z: 10
        acceptedButtons: Qt.NoButton
        cursorShape: Qt.PointingHandCursor
        onWheel: wheel => {
            wsWheelTimer.restart();
            root.wheelAccumulator += wheel.angleDelta.y;
            const threshold = 120;
            if (Math.abs(root.wheelAccumulator) >= threshold) {
                let steps = Math.trunc(root.wheelAccumulator / threshold);
                root.wheelAccumulator = root.wheelAccumulator % threshold;

                if (root.workspaceCount > 1) {
                    let cur = root.activeIndex;
                    let nextIndex = 0;
                    if (cur < 0) {
                        nextIndex = steps > 0 ? (root.workspaceCount - 1) : 0;
                    } else {
                        if (steps > 0) {
                            nextIndex = (cur - 1 + root.workspaceCount) % root.workspaceCount;
                        } else if (steps < 0) {
                            nextIndex = (cur + 1) % root.workspaceCount;
                        }
                    }
                    if (nextIndex !== root.activeIndex) {
                        root.focusWorkspace(nextIndex);
                    }
                }
            }
        }
    }

    Loader {
        id: faceLoader
        z: 2
        anchors.top: parent.top
        anchors.topMargin: s(isCompact ? 18 : 22) / 2
        anchors.horizontalCenter: parent.horizontalCenter
        source: BarModuleRegistry.variantFaceFile("workspaces", root.workspacesStyle, true)
        onLoaded: {
            attachModel();
            Qt.callLater(attachModel);
        }
    }

    Binding {
        target: faceLoader.item
        property: "widget"
        value: root
    }
}
