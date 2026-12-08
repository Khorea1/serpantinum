import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../"
import "../../reusables"

PanelWindow {
    id: popup
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.namespace: "serpantinum-preset-install"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    screen: ScreenResolver.resolve()

    readonly property var detail: CommunityPresets.popupDetail
    readonly property var fileInfo: CommunityPresets.popupFile
    readonly property bool fileMode: CommunityPresets.popupMode === "file"
    readonly property bool busy: CommunityPresets.installingId !== "" || CommunityPresets.pendingApplyId !== ""
    readonly property bool ready: CommunityPresets.ready && CommunityPresets.popupState === "ready" && !busy
    readonly property bool installed: CommunityPresets.isInstalled(CommunityPresets.popupId)
    readonly property string errorText: CommunityPresets.errorFor(CommunityPresets.popupState === "ready" || CommunityPresets.popupState === "loading" ? CommunityPresets.lastError : CommunityPresets.popupState)
    property bool awaitingInstall: false
    property bool installSucceeded: false

    function s(value) { return Scaler.s(value); }
    function cancel() { if (!busy) CommunityPresets.closePopup(); }
    function install(applyAfter) {
        if (!ready) return;
        if (CommunityPresets.isInstalled(CommunityPresets.popupId)) {
            let doc = CommunityPresets.installed.find(p => p.id === CommunityPresets.popupId);
            if (!applyAfter || CommunityPresets.apply(doc)) CommunityPresets.closePopup();
            return;
        }
        awaitingInstall = true;
        installSucceeded = false;
        let started = fileMode ? CommunityPresets.installLocal(applyAfter) : CommunityPresets.install(detail, applyAfter);
        if (!started) awaitingInstall = false;
    }

    Connections {
        target: CommunityPresets
        function onInstallFinished(id, ok) {
            if (id !== CommunityPresets.popupId || !popup.awaitingInstall) return;
            popup.installSucceeded = ok;
            if (!ok) popup.awaitingInstall = false;
            else if (CommunityPresets.pendingApplyId === "") CommunityPresets.closePopup();
        }
        function onPendingApplyIdChanged() {
            if (popup.awaitingInstall && popup.installSucceeded && CommunityPresets.pendingApplyId === "" && CommunityPresets.installingId === "") CommunityPresets.closePopup();
        }
    }

    FocusScope {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: event => { popup.cancel(); event.accepted = true; }

        Rectangle { anchors.fill: parent; color: "#99000000" }
        MouseArea { anchors.fill: parent; onClicked: popup.cancel() }

        Rectangle {
            id: card
            anchors.centerIn: parent
            width: Math.min(popup.s(780), parent.width - popup.s(32))
            height: Math.min(body.implicitHeight + popup.s(40), parent.height - popup.s(32))
            color: ThemeBackend.base
            radius: ThemeBackend.clampedBorderRadius
            MouseArea { anchors.fill: parent }

            Flickable {
                anchors.fill: parent
                anchors.margins: popup.s(20)
                contentWidth: width
                contentHeight: body.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}

                ColumnLayout {
                    id: body
                    width: parent.width
                    spacing: popup.s(16)
                    Text {
                        Layout.fillWidth: true
                        text: popup.detail ? String(popup.detail.name || CommunityPresets.popupId) : I18n.t("guide.general.presets.community.loading", "Loading preset…")
                        textFormat: Text.PlainText
                        color: ThemeBackend.text
                        font.family: ThemeBackend.fontFamily
                        font.pixelSize: popup.s(22)
                        font.bold: true
                        wrapMode: Text.WordWrap
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: popup.fileMode || !!(popup.detail && popup.detail.author)
                        text: popup.fileMode ? I18n.t("guide.general.presets.community.from_file", "From a file") : (popup.detail && popup.detail.author ? String(popup.detail.author.login || "") : "")
                        textFormat: Text.PlainText
                        color: ThemeBackend.subtext0
                        font.family: ThemeBackend.fontFamily
                        font.pixelSize: popup.s(13)
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: width * (popup.fileInfo ? popup.fileInfo.snapshot.height / popup.fileInfo.snapshot.width : 9 / 16)
                        color: ThemeBackend.mantle
                        clip: true
                        Image {
                            anchors.fill: parent
                            source: popup.fileMode ? (popup.fileInfo && /\.(jpe?g|png|webp)$/.test(popup.fileInfo.wallpaper) ? "file://" + popup.fileInfo.dir + "/" + popup.fileInfo.wallpaper : "") : (popup.detail ? CommunityPresets.safeImage(popup.detail.previewUrl) : "")
                            sourceSize: Qt.size(1200, 1200)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                        }
                        Item {
                            width: popup.fileInfo ? popup.fileInfo.snapshot.width : 1
                            height: popup.fileInfo ? popup.fileInfo.snapshot.height : 1
                            transformOrigin: Item.TopLeft
                            scale: parent.width / width
                            Repeater {
                                model: popup.fileInfo ? popup.fileInfo.snapshot.layers : []
                                Image {
                                    required property var modelData
                                    x: modelData.x; y: modelData.y; width: modelData.w; height: modelData.h
                                    source: "file://" + popup.fileInfo.dir + "/" + modelData.file
                                    asynchronous: true
                                    sourceSize: Qt.size(1600, 1600)
                                }
                            }
                        }
                        BusyIndicator { anchors.centerIn: parent; running: CommunityPresets.popupState === "loading" || popup.busy; visible: running }
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: popup.busy
                        text: CommunityPresets.installingId !== "" ? I18n.t("guide.general.presets.community.installing", "Installing preset…") : I18n.t("guide.general.presets.community.applying", "Applying preset…")
                        wrapMode: Text.WordWrap
                        color: ThemeBackend.text
                        font.family: ThemeBackend.fontFamily
                        font.pixelSize: popup.s(13)
                    }
                    Text {
                        Layout.fillWidth: true
                        visible: popup.errorText !== ""
                        text: popup.errorText
                        textFormat: Text.PlainText
                        wrapMode: Text.WordWrap
                        color: ThemeBackend.red
                        font.family: ThemeBackend.fontFamily
                        font.pixelSize: popup.s(13)
                    }
                    Text {
                        Layout.fillWidth: true
                        text: I18n.t("guide.general.presets.community.apply_notice", "Applying replaces visual settings and widgets. Save your current setup first if you want to restore it.")
                        wrapMode: Text.WordWrap
                        color: ThemeBackend.subtext0
                        font.family: ThemeBackend.fontFamily
                        font.pixelSize: popup.s(13)
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: popup.s(8)
                        Button { text: I18n.t("guide.general.presets.confirm.cancel", "Cancel"); enabled: !popup.busy; onClicked: popup.cancel() }
                        Button { text: I18n.t("guide.general.presets.community.install_only", "Install"); enabled: popup.ready && !popup.installed; onClicked: popup.install(false) }
                        Button { text: popup.installed ? I18n.t("guide.general.presets.confirm.apply", "Apply") : I18n.t("guide.general.presets.community.install_apply", "Install and apply"); enabled: popup.ready; onClicked: popup.install(true) }
                    }
                }
            }
        }
    }
}
