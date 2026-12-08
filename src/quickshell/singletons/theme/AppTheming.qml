pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"

Item {
    id: root
    property var apps: []
    property string outputDir: ""
    property string templateDir: ""
    property string lastError: ""
    property bool loaded: false
    property bool busy: false
    property bool refreshPending: false
    property var result: null
    readonly property string scriptPath: Caching.serpantinumDir + "/scripts/theming/app_themes.py"
    readonly property string palettePath: (Quickshell.env("QS_COLORS_JSON") || (Caching.stateDir + "/qs_colors.json")).replace(/^~\//, Caching.home + "/")

    function refresh() {
        if (busy) {
            refreshPending = true;
            return;
        }
        run("list", "");
    }

    function run(operation, appId, profile) {
        if (busy) return false;
        let command = ["python3", scriptPath, "--state-dir", Caching.stateDir,
                       "--palette", palettePath, "--action", operation, "--json"];
        if (appId) command.push("--app", appId);
        if (profile) command.push("--profile", profile);
        lastError = "";
        result = null;
        busy = true;
        process.command = command;
        process.running = true;
        return true;
    }

    function copy(value) {
        Quickshell.execDetached(["wl-copy", "--", String(value)]);
    }

    function open(path) {
        if (path) Quickshell.execDetached(["xdg-open", path]);
    }

    Connections {
        target: Matugen
        enabled: root.loaded
        function onGenerationFinished(success) {
            if (success) root.refresh();
        }
    }

    Process {
        id: process
        running: false
        stdout: StdioCollector {
            id: output
            onStreamFinished: {
                try { root.result = JSON.parse(output.text); }
                catch (e) { root.result = null; }
            }
        }
        stderr: StdioCollector { id: errors }
        onExited: code => {
            let result = root.result;
            if (result && Array.isArray(result.apps)) {
                root.apps = result.apps;
                root.outputDir = result.outputDir || "";
                root.templateDir = result.templateDir || "";
                root.loaded = true;
            }
            if (code !== 0 || !result || !result.ok) {
                root.lastError = (result && result.error) || errors.text.trim() || I18n.t("guide.theme.apps.failed");
            } else if (result.editPath) {
                root.open(root.templateDir);
            }
            root.result = null;
            root.busy = false;
            if (root.refreshPending) {
                root.refreshPending = false;
                Qt.callLater(root.refresh);
            }
        }
    }
}
