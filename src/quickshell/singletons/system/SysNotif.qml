pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "../../"
import "BatteryNotificationState.js" as BatteryState

Item {
    id: root

    readonly property bool hasBattery: UPower.displayDevice.ready && UPower.displayDevice.isLaptopBattery && UPower.displayDevice.isPresent
    readonly property bool isDesktop: UPower.displayDevice.ready ? !root.hasBattery : (typeof SystemInfo !== "undefined" ? SystemInfo.isDesktop : true)
    readonly property int batteryPercentage: root.hasBattery ? Math.round(UPower.displayDevice.percentage * 100) : 0
    readonly property bool isCharging: root.hasBattery && (UPower.displayDevice.state === UPowerDeviceState.Charging || UPower.displayDevice.state === UPowerDeviceState.FullyCharged)
    readonly property string stateFilePath: Caching.runDir + "/battery_notif_state.json"

    property bool stateLoaded: false
    property var notificationState: BatteryState.initialState()

    FileView {
        id: stateFile
        path: root.stateFilePath
        preload: true
        atomicWrites: true
        watchChanges: false
        printErrors: false
        onLoaded: root.loadState(text())
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound)
                console.warn("SysNotif: could not load battery notification state", error);
            root.loadState("");
        }
        onSaveFailed: error => console.warn("SysNotif: could not persist battery notification state", error)
    }

    Timer {
        id: retryTimer
        repeat: false
        onTriggered: root.checkBattery()
    }

    function loadState(text) {
        if (root.stateLoaded) return;
        root.notificationState = BatteryState.restore(text);
        root.stateLoaded = true;
        Qt.callLater(root.checkBattery);
    }

    function updateState(next) {
        if (JSON.stringify(next) === JSON.stringify(root.notificationState)) return;
        root.notificationState = next;
        stateFile.setText(JSON.stringify(next) + "\n");
    }

    function sendNotification(type, pct) {
        let prefix = "sysnotif.battery." + type;
        let title = I18n.t(prefix + "_title");
        let body = I18n.t(prefix + "_body", { pct: pct.toString() });
        if (title === prefix + "_title" || body === prefix + "_body") return false;
        let icon = type === "full" ? "battery-full-charged" : (type === "critical" ? "battery-level-0-symbolic" : "battery-level-20-symbolic");
        Quickshell.execDetached([
            "notify-send", "-a", I18n.t("sysnotif.battery.app_name", "System"),
            "-u", type === "full" ? "normal" : "critical", "-i", icon,
            title, body
        ]);
        return true;
    }

    function checkBattery() {
        retryTimer.stop();
        if (!root.stateLoaded || !root.hasBattery || !I18n.isReady) return;

        let pct = root.batteryPercentage;
        let now = Date.now();
        let fullyCharged = UPower.displayDevice.state === UPowerDeviceState.FullyCharged;
        let result = BatteryState.evaluate(root.notificationState, pct, root.isCharging, fullyCharged, now);
        if (result.event && result.delay > 0) {
            retryTimer.interval = result.delay;
            retryTimer.restart();
        } else if (result.event && root.sendNotification(result.event, pct)) {
            result.state = BatteryState.acknowledge(result.state, result.event, now);
        }
        root.updateState(result.state);
    }

    // Coalesce device updates so percentage and charging state are consistent.
    onHasBatteryChanged: Qt.callLater(root.checkBattery)
    onBatteryPercentageChanged: Qt.callLater(root.checkBattery)
    onIsChargingChanged: Qt.callLater(root.checkBattery)

    Connections {
        target: I18n
        function onLanguageChanged() { Qt.callLater(root.checkBattery); }
    }

    Connections {
        target: UPower.displayDevice
        function onStateChanged() { Qt.callLater(root.checkBattery); }
    }
}
