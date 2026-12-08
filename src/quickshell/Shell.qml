import QtQuick
import Quickshell
import Quickshell.Io
import "widgets"

ShellRoot {
    id: shellRoot
    property bool bluetoothAgentUnavailable: false
    readonly property bool bluetoothPairingAgentEnabled: Config.dataReady && Config.getSetting("network.bluetooth.pairingAgent", false) === true

    onBluetoothPairingAgentEnabledChanged: {
        if (!bluetoothPairingAgentEnabled) {
            btAgentRestartTimer.stop();
            bluetoothAgentUnavailable = false;
        }
    }
    readonly property bool performanceMode: !!(Config.getSetting("general", {}).performance)
    readonly property bool quickactionsEnabled: Config.getSetting("general", {}).quickactions !== false
    readonly property bool dockEnabled: Config.getSetting("dock", {}).enabled !== false

    Connections {
        target: Quickshell
        function onReloadCompleted() { Quickshell.inhibitReloadPopup() }
        function onReloadFailed(errorString) { Quickshell.inhibitReloadPopup() }
        function onScreensChanged() { ShellRouter.closeDisconnected() }
    }

    ScreenshotOverlay {}
    Main {}
    Bar {}
    Lock {}
    WidgetRedactor {}

    Launcher {}
    Clipboard {}
    Emoji {}
    PickWindow {}

    Polkit {}
    PopoutManager {}

    Loader {
        active: dockEnabled
        sourceComponent: Dock {}
    }

    Loader {
        active: !performanceMode
        sourceComponent: Idle {}
    }
    Process {
        id: btAgentProc
        running: shellRoot.bluetoothPairingAgentEnabled && !shellRoot.bluetoothAgentUnavailable && !btAgentRestartTimer.running
        command: ["sh", "-c", "command -v serpantinum-core >/dev/null 2>&1 || exit 127; exec serpantinum-core bluetooth agent"]
        onExited: function(exitCode) {
            if (!shellRoot.bluetoothPairingAgentEnabled) return;
            if (exitCode === 127 || exitCode === 2) {
                shellRoot.bluetoothAgentUnavailable = true;
                console.warn("Bluetooth pairing agent requires serpantinum-core with bluetooth agent support");
            } else {
                btAgentRestartTimer.restart();
            }
        }
    }

    Timer {
        id: btAgentRestartTimer
        interval: 10000
        repeat: false
    }

    Variants {
        model: performanceMode ? [] : Quickshell.screens
        delegate: WidgetLoader {
            required property var modelData
            screen: modelData
            monitorName: modelData.name
        }
    }
    Loader {
        active: !performanceMode
        sourceComponent: WallpaperEngine {}
    }
    Loader {
        active: !performanceMode && quickactionsEnabled
        sourceComponent: Floating {}
    }

    Component.onDestruction: NiriState.unsubscribe()

    Component.onCompleted: {
        Qt.application.organization = "serpantinum";
        Qt.application.domain = "serpantinum.org";
        Qt.application.name = "serpantinum";
        // Keep focused-output state available even with no workspace face loaded.
        NiriState.subscribe();
        FirstLaunch.checkFirstLaunch();
        SysNotif.checkBattery();
        CommunityPresets.registerUrlHandler();
    }
}
