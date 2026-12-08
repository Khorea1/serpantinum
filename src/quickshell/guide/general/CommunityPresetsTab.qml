import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../"
import "../../reusables"

Item {
    id: tab
    required property var rootObj
    required property int tabIndex
    anchors.fill: parent
    visible: rootObj.currentTab === tabIndex
    property bool skipConfirm: false
    property var presets: []
    property string localError: ""
    readonly property string presetsDir: Caching.stateDir + "/settings-presets"
    readonly property string skipConfirmPath: Caching.stateDir + "/guide/skip_preset_confirm"

    function reloadPresets() {
        if (listProc.running) return;
        listProc.command = ["bash", "-c", "set -o pipefail; for f in \"$1\"/*/*.json; do [ -f \"$f\" ] || continue; jq -c . \"$f\" || exit 1; done | jq -s .", "_", presetsDir];
        listProc.running = true;
        CommunityPresets.reloadInstalled();
    }
    function presetDir(preset) { return presetsDir + "/" + preset.id; }
    function savePreset(name) {
        if (saveProc.running) return;
        let screen = ScreenResolver.resolve();
        let doc = {
            id: "s" + Date.now().toString(36), name: name, created: Date.now(),
            settings: CommunityPresets.plain(Config.rawSettings),
            wallpapers: CommunityPresets.plain(Wallpaper.screenWallpaperPaths),
            lockscreen: LockLayoutStore.toData(),
            snapshot: { screen: screen ? screen.name : "", width: screen ? screen.width : 1920, height: screen ? screen.height : 1080 }
        };
        saveProc.command = ["bash", "-c",
            "umask 077; mkdir -p \"$1/$2\" || exit 1; widgets='{}'; for f in \"$3\"/*/layout.json; do [ -f \"$f\" ] || continue; mon=${f%/layout.json}; mon=${mon##*/}; widgets=$(jq -c --arg mon \"$mon\" --slurpfile list \"$f\" '. + {($mon): $list[0]}' <<< \"$widgets\") || exit 1; done; jq --argjson widgets \"$widgets\" '.widgets = $widgets' <<< \"$4\" > \"$1/$2/$2.json.part\" && mv -- \"$1/$2/$2.json.part\" \"$1/$2/$2.json\"",
            "_", presetsDir, doc.id, Caching.stateDir + "/widgets", JSON.stringify(doc)];
        saveProc.running = true;
    }
    function applyPreset(preset) {
        if (preset.community) return CommunityPresets.apply(preset);
        Config.updateJsonBulk(preset.settings || {});
        let walls = preset.wallpapers || {};
        Quickshell.screens.forEach(function(screen) {
            if (walls[screen.name]) Wallpaper.setWallpaper(screen.name, walls[screen.name], "fade");
        });
        let widgets = preset.widgets || {};
        Object.keys(widgets).forEach(mon => CommunityPresets.applyWidgets(mon, widgets[mon]));
        if (preset.lockscreen) {
            if (LockLayoutStore.applyData(preset.lockscreen)) LockLayoutStore.saveNow();
        } else if (preset.lockscreen === null) {
            LockLayoutStore.reset();
            LockLayoutStore.saveNow();
        }
        return true;
    }
    function requestApply(preset) {
        if (skipConfirm) applyPreset(preset);
        else confirm.openFor(preset);
    }
    function exportPreset(preset) { CommunityPresets.shareBundle(preset, presetDir(preset), null, false); }
    function sharePreset(preset) { CommunityPresets.shareBundle(preset, presetDir(preset), null, true); }
    function deletePreset(preset) {
        if (!CommunityPresets.validId(preset.id) || deleteProc.running) return;
        deleteProc.command = ["rm", "-rf", "--", presetDir(preset)];
        deleteProc.running = true;
    }

    onVisibleChanged: {
        if (visible) reloadPresets();
        else { confirm.close(); savePopup.close(); filePicker.close(); }
    }
    Component.onCompleted: reloadPresets()

    FileView {
        path: tab.skipConfirmPath
        printErrors: false
        onLoaded: tab.skipConfirm = text().trim() === "1"
    }
    Process {
        id: listProc
        onExited: exitCode => {
            if (exitCode !== 0) tab.localError = I18n.t("guide.general.presets.load_failed", "Could not read saved setups");
        }
        stdout: StdioCollector {
            onStreamFinished: {
                try { tab.presets = JSON.parse(text).filter(p => p && CommunityPresets.validId(p.id)).sort((a, b) => b.created - a.created); }
                catch (e) { tab.localError = I18n.t("guide.general.presets.load_failed", "Could not read saved setups"); }
            }
        }
    }
    Process {
        id: saveProc
        onExited: exitCode => {
            tab.localError = exitCode === 0 ? "" : I18n.t("guide.general.presets.save.failed", "Could not save this setup");
            tab.reloadPresets();
        }
    }
    Process {
        id: deleteProc
        onExited: exitCode => {
            tab.localError = exitCode === 0 ? "" : I18n.t("guide.general.presets.delete_failed", "Could not delete this setup");
            tab.reloadPresets();
        }
    }
    SaveSettingsPresetPopup { id: savePopup; rootObj: tab.rootObj; onSaveRequested: name => tab.savePreset(name) }
    ApplyPresetConfirmPopup {
        id: confirm
        rootObj: tab.rootObj
        onConfirmed: (preset, dontShowAgain) => {
            if (dontShowAgain) {
                tab.skipConfirm = true;
                Quickshell.execDetached(["bash", "-c", "mkdir -p \"$(dirname \"$1\")\" && printf '1\\n' > \"$1\"", "_", tab.skipConfirmPath]);
            }
            tab.applyPreset(preset);
        }
    }
    FilePicker {
        id: filePicker
        rootObj: tab.rootObj
        titleText: I18n.t("guide.general.presets.community.open_file", "Open preset file")
        nameFilters: ["*.serp.zip"]
        onFileSelected: (path, name) => {
            let local = String(path);
            if (local.indexOf("file://") === 0) local = decodeURIComponent(local.slice(7));
            CommunityPresets.openInstallFile(local);
        }
    }

    Flickable {
        anchors.fill: parent
        anchors.margins: rootObj.s(8)
        contentWidth: width
        contentHeight: content.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        ColumnLayout {
            readonly property var owner: tab
            id: content
            width: parent.width
            spacing: rootObj.s(16)
            Flow {
                Layout.fillWidth: true
                spacing: rootObj.s(8)
                Button { text: I18n.t("guide.general.presets.save.button", "Save preset"); enabled: !saveProc.running; onClicked: savePopup.openPopup() }
                Button { text: I18n.t("guide.general.presets.community.open_file", "Open preset file"); enabled: CommunityPresets.ready; onClicked: filePicker.openWithOptionalPath("") }
                Button { text: I18n.t("guide.general.presets.community.browse_button", "Browse presets"); onClicked: Qt.openUrlExternally(CommunityPresets.browseUrl) }
                Button { text: I18n.t("guide.general.presets.community.reset_lock", "Restore default lock screen"); visible: LockLayoutStore.enabled; onClicked: { LockLayoutStore.reset(); LockLayoutStore.saveNow(); } }
            }
            Text {
                Layout.fillWidth: true
                visible: tab.localError !== "" || CommunityPresets.lastError !== ""
                text: tab.localError || CommunityPresets.errorFor(CommunityPresets.lastError)
                wrapMode: Text.WordWrap
                color: ThemeBackend.red
                font.family: ThemeBackend.fontFamily
            }
            Text {
                text: I18n.t("guide.general.presets.saved", "Your saved setups")
                color: ThemeBackend.text
                font.family: ThemeBackend.fontFamily
                font.pixelSize: rootObj.s(16)
                font.bold: true
            }
            Text {
                Layout.fillWidth: true
                visible: tab.presets.length === 0
                text: I18n.t("guide.general.presets.empty", "No presets yet. Save your current setup to create one")
                color: ThemeBackend.subtext0
                font.family: ThemeBackend.fontFamily
                wrapMode: Text.WordWrap
            }
            ColumnLayout {
                Layout.fillWidth: true
                Repeater {
                    model: tab.presets
                    SettingsPresetCard {
                        tab: content.owner
                        tileWidth: content.width
                    }
                }
            }
            CommunityPresetsView { tab: content.owner }
        }
    }
}
