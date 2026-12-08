import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../"
import "../../reusables"

Item {
    id: page
    required property var rootObj
    property string selectedId: ""
    property string pendingOperation: ""
    property string pendingId: ""
    property string pendingProfile: ""
    onSelectedIdChanged: {
        if (profilePath) profilePath.text = "";
        clearConfirmation();
    }
    property bool installedOnly: true
    readonly property var selectedApp: AppTheming.apps.find(app => app.id === selectedId) || null
    readonly property int enabledCount: AppTheming.apps.filter(app => app.enabled).length
    readonly property var filteredApps: {
        let query = search.text.toLowerCase().trim();
        return AppTheming.apps.filter(app => (app.enabled || !installedOnly || app.installed)
            && (!query || (app.name + " " + app.id + " " + app.category).toLowerCase().includes(query)))
            .sort((a, b) => Number(b.enabled) - Number(a.enabled) || a.name.localeCompare(b.name));
    }

    function t(key) { return I18n.t("guide.theme.apps." + key); }
    function s(value) { return rootObj.s(value); }
    function request(operation, app) {
        pendingOperation = operation;
        pendingId = app.id;
        pendingProfile = operation === "link" && app.linkKind === "profile" ? profilePath.text.trim() : "";
    }
    function clearConfirmation() {
        pendingOperation = "";
        pendingId = "";
        pendingProfile = "";
    }
    Component.onCompleted: AppTheming.refresh()
    onVisibleChanged: {
        if (visible) AppTheming.refresh();
        else clearConfirmation();
    }

    component ActionButton: ClickButton {
        cornerRadius: ThemeBackend.borderRadius
        textFontSize: page.s(12)
        implicitHeight: page.s(30)
        accentColor: ThemeBackend.surface1
        textColor: ThemeBackend.text
        enabled: !AppTheming.busy
        opacity: enabled ? 1 : 0.5
    }

    component LabelText: Text {
        font.family: ThemeBackend.fontFamily
        font.pixelSize: page.s(12)
        color: ThemeBackend.text
        textFormat: Text.PlainText
        wrapMode: Text.Wrap
    }

    Flickable {
        id: appsScroll
        anchors.fill: parent
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        contentWidth: width
        contentHeight: content.implicitHeight + page.s(16)
        ColumnLayout {
            id: content
            x: page.s(12)
            width: Math.max(0, parent.width - page.s(24))
            spacing: page.s(10)

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: header.implicitHeight + page.s(24)
                radius: ThemeBackend.borderRadius
                color: ThemeBackend.surface0
                ColumnLayout {
                    id: header
                    anchors.fill: parent
                    anchors.margins: page.s(12)
                    spacing: page.s(8)
                    RowLayout {
                        Layout.fillWidth: true
                        LabelText {
                            Layout.fillWidth: true
                            text: page.t("title") + " · " + page.enabledCount
                            font.bold: true
                            font.pixelSize: page.s(18)
                        }
                        ActionButton {
                            buttonText: page.t("refresh")
                            buttonIcon: "󰑐"
                            onClicked: AppTheming.refresh()
                        }
                        ActionButton {
                            buttonText: page.t("generate")
                            buttonIcon: "󰏘"
                            accentColor: ThemeBackend.mauve
                            textColor: ThemeBackend.crust
                            enabled: !AppTheming.busy && page.enabledCount > 0
                            onClicked: AppTheming.run("apply", "")
                        }
                    }
                    LabelText {
                        Layout.fillWidth: true
                        text: page.t("description")
                        color: ThemeBackend.subtext0
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Repeater {
                            model: [ThemeBackend.crust, ThemeBackend.surface0, ThemeBackend.text,
                                    ThemeBackend.blue, ThemeBackend.mauve, ThemeBackend.green,
                                    ThemeBackend.peach, ThemeBackend.red]
                            Rectangle {
                                required property color modelData
                                Layout.fillWidth: true
                                implicitHeight: page.s(24)
                                radius: page.s(5)
                                color: modelData
                                border.width: 1
                                border.color: ThemeBackend.surface1
                            }
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        ActionButton {
                            buttonText: page.t("open_output")
                            buttonIcon: "󰉋"
                            enabled: AppTheming.loaded && AppTheming.apps.some(app => app.generated)
                            onClicked: AppTheming.open(AppTheming.outputDir)
                        }
                        LabelText {
                            Layout.fillWidth: true
                            text: AppTheming.busy ? page.t("working") : page.t("opt_in")
                            color: ThemeBackend.subtext0
                        }
                    }
                }
            }

            LabelText {
                Layout.fillWidth: true
                visible: AppTheming.lastError !== ""
                color: ThemeBackend.red
                text: AppTheming.lastError
            }

            RowLayout {
                Layout.fillWidth: true
                TextField {
                    id: search
                    Layout.fillWidth: true
                    placeholderText: page.t("search")
                    font.family: ThemeBackend.fontFamily
                    font.pixelSize: page.s(12)
                    color: ThemeBackend.text
                    placeholderTextColor: ThemeBackend.subtext0
                    background: Rectangle { radius: ThemeBackend.borderRadius; color: ThemeBackend.surface0 }
                }
                ActionButton {
                    buttonText: page.installedOnly ? page.t("installed") : page.t("all")
                    onClicked: page.installedOnly = !page.installedOnly
                }
            }

            LabelText {
                Layout.fillWidth: true
                visible: page.filteredApps.length === 0
                text: AppTheming.busy ? page.t("working") : page.t("empty")
                color: ThemeBackend.subtext0
            }

            GridLayout {
                Layout.fillWidth: true
                columns: width >= page.s(420) ? 2 : 1
                columnSpacing: page.s(8)
                rowSpacing: page.s(8)
                Repeater {
                    model: page.filteredApps
                    Rectangle {
                        id: card
                        required property var modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 0
                        implicitHeight: cardContent.implicitHeight + page.s(16)
                        radius: ThemeBackend.borderRadius
                        color: ThemeBackend.surface0
                        border.width: 1
                        border.color: page.selectedId === modelData.id ? ThemeBackend.mauve : ThemeBackend.surface1
                        ColumnLayout {
                            id: cardContent
                            anchors.fill: parent
                            anchors.margins: page.s(8)
                            spacing: page.s(6)
                            LabelText {
                                Layout.fillWidth: true
                                font.bold: true
                                text: card.modelData.name
                            }
                            LabelText {
                                Layout.fillWidth: true
                                text: !card.modelData.installed ? page.t("not_detected") : (card.modelData.enabled ? page.t("enabled") : page.t("disabled"))
                                color: card.modelData.enabled ? ThemeBackend.green : ThemeBackend.subtext0
                            }
                            RowLayout {
                                Layout.fillWidth: true
                                ActionButton {
                                    Layout.fillWidth: true
                                    buttonText: card.modelData.enabled ? page.t("disable") : page.t("enable")
                                    accentColor: card.modelData.enabled ? ThemeBackend.surface1 : ThemeBackend.mauve
                                    textColor: card.modelData.enabled ? ThemeBackend.text : ThemeBackend.crust
                                    onClicked: {
                                        if (card.modelData.enabled && card.modelData.link === "linked") {
                                            page.selectedId = card.modelData.id;
                                            page.request("disable", card.modelData);
                                            Qt.callLater(function() { details.ensureVisible(); });
                                        } else AppTheming.run(card.modelData.enabled ? "disable" : "enable", card.modelData.id);
                                    }
                                }
                                ActionButton {
                                    buttonText: page.t("details")
                                    onClicked: {
                                        page.clearConfirmation();
                                        page.selectedId = card.modelData.id;
                                        Qt.callLater(function() { details.ensureVisible(); });
                                    }
                                }
                            }
                            LabelText {
                                Layout.fillWidth: true
                                visible: card.modelData.error !== ""
                                text: card.modelData.error
                                color: ThemeBackend.red
                            }
                        }
                    }
                }
            }

            Rectangle {
                id: details
                Layout.fillWidth: true
                visible: page.selectedApp !== null
                implicitHeight: detailContent.implicitHeight + page.s(24)
                radius: ThemeBackend.borderRadius
                color: ThemeBackend.surface0
                function ensureVisible() {
                    if (visible) {
                        let flick = appsScroll;
                        flick.contentY = Math.max(0, Math.min(y, flick.contentHeight - flick.height));
                    }
                }
                ColumnLayout {
                    id: detailContent
                    anchors.fill: parent
                    anchors.margins: page.s(12)
                    spacing: page.s(8)
                    LabelText {
                        Layout.fillWidth: true
                        font.pixelSize: page.s(16)
                        font.bold: true
                        text: page.selectedApp ? page.selectedApp.name : ""
                    }
                    LabelText {
                        Layout.fillWidth: true
                        text: page.selectedApp ? page.selectedApp.output : ""
                        color: ThemeBackend.subtext0
                        wrapMode: Text.WrapAnywhere
                    }
                    LabelText {
                        Layout.fillWidth: true
                        text: page.selectedApp ? page.selectedApp.manual : ""
                        wrapMode: Text.WrapAnywhere
                    }
                    LabelText {
                        Layout.fillWidth: true
                        visible: page.selectedApp && page.selectedApp.custom
                        text: page.selectedApp ? page.t("custom_path") + ": " + AppTheming.templateDir + "/" + page.selectedApp.id + ".template" : ""
                        wrapMode: Text.WrapAnywhere
                        color: ThemeBackend.subtext0
                    }
                    TextField {
                        id: profilePath
                        Layout.fillWidth: true
                        visible: page.selectedApp && page.selectedApp.linkKind === "profile" && page.selectedApp.link === "available"
                        enabled: visible && !AppTheming.busy && page.pendingOperation === ""
                        placeholderText: page.t(page.selectedApp && page.selectedApp.id === "gtk" ? "gtk_path" : "profile_path")
                        font.family: ThemeBackend.fontFamily
                        font.pixelSize: page.s(12)
                        color: ThemeBackend.text
                        placeholderTextColor: ThemeBackend.subtext0
                        background: Rectangle { radius: ThemeBackend.borderRadius; color: ThemeBackend.surface1 }
                    }
                    LabelText {
                        Layout.fillWidth: true
                        visible: page.selectedApp && page.selectedApp.linkKind === "profile" && page.selectedApp.config !== ""
                        text: visible ? page.selectedApp.config : ""
                        wrapMode: Text.WrapAnywhere
                        color: ThemeBackend.subtext0
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: page.s(6)
                        ActionButton {
                            buttonText: page.t("copy")
                            onClicked: AppTheming.copy(page.selectedApp.manual)
                        }
                        ActionButton {
                            buttonText: page.t("open_theme")
                            enabled: page.selectedApp && page.selectedApp.generated && !AppTheming.busy
                            onClicked: AppTheming.open(page.selectedApp.output)
                        }
                        ActionButton {
                            buttonText: page.t("customize")
                            onClicked: AppTheming.run("customize", page.selectedId)
                        }
                        ActionButton {
                            buttonText: page.t("open_templates")
                            visible: page.selectedApp && page.selectedApp.custom
                            onClicked: AppTheming.open(AppTheming.templateDir)
                        }
                        ActionButton {
                            buttonText: page.t("reset")
                            enabled: page.selectedApp && page.selectedApp.custom && !AppTheming.busy
                            onClicked: page.request("reset", page.selectedApp)
                        }
                        ActionButton {
                            visible: page.selectedApp && page.selectedApp.canReload
                            enabled: page.selectedApp && page.selectedApp.enabled && !AppTheming.busy
                            buttonText: page.t(page.selectedApp && page.selectedApp.id === "kitty" ? "reload_kitty" : "reload_bat")
                            onClicked: AppTheming.run("reload", page.selectedId)
                        }
                        ActionButton {
                            visible: page.selectedApp && ["available", "linked"].includes(page.selectedApp.link)
                            enabled: page.selectedApp && page.selectedApp.enabled && !AppTheming.busy
                                && (page.selectedApp.linkKind !== "profile" || page.selectedApp.link === "linked" || profilePath.text.trim().startsWith("/"))
                            buttonText: page.selectedApp && page.selectedApp.linkKind === "profile"
                                ? page.t(page.selectedApp.id === "gtk" ? (page.selectedApp.link === "linked" ? "unlink_gtk" : "link_gtk") : (page.selectedApp.link === "linked" ? "unlink_profile" : "link_profile"))
                                : page.selectedApp && page.selectedApp.linkKind === "json"
                                ? page.t(page.selectedApp.link === "linked" ? "unlink_json" : "link_json")
                                : page.selectedApp && page.selectedApp.linkKind === "file"
                                ? page.t(page.selectedApp.link === "linked" ? "uninstall_file" : "install_file")
                                : page.t(page.selectedApp && page.selectedApp.link === "linked" ? "unlink" : "link")
                            onClicked: page.request(page.selectedApp.link === "linked" ? "unlink" : "link", page.selectedApp)
                        }
                    }
                    LabelText {
                        Layout.fillWidth: true
                        text: !page.selectedApp ? "" : (page.selectedApp.linkKind === "profile"
                            ? page.t(page.selectedApp.id === "gtk" ? (page.selectedApp.link === "linked" ? "gtk_linked" : page.selectedApp.link === "modified" ? "profile_modified" : "gtk_available") : (page.selectedApp.link === "linked" ? "profile_linked" : page.selectedApp.link === "modified" ? "profile_modified" : "profile_available"))
                            : page.selectedApp.linkKind === "json"
                            ? page.t(page.selectedApp.link === "linked" ? "json_linked"
                                : page.selectedApp.link === "modified" ? "json_modified"
                                : page.selectedApp.link === "available" ? "json_available" : "json_unavailable")
                            : page.selectedApp.linkKind === "file"
                            ? page.t(page.selectedApp.link === "linked" ? "file_linked"
                                : page.selectedApp.link === "modified" ? "file_modified"
                                : page.selectedApp.link === "available" ? "file_available" : "file_unavailable")
                            : (page.selectedApp.link === "linked" ? page.t("linked")
                                : page.selectedApp.link === "modified" ? page.t("modified")
                                : page.selectedApp.link === "manual" && page.selectedApp.config !== "" ? page.t("unavailable") : page.t("manual")))
                        color: ThemeBackend.subtext0
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        visible: page.pendingOperation !== "" && page.pendingId === page.selectedId
                        color: ThemeBackend.surface1
                        radius: ThemeBackend.borderRadius
                        implicitHeight: confirmContent.implicitHeight + page.s(16)
                        ColumnLayout {
                            id: confirmContent
                            anchors.fill: parent
                            anchors.margins: page.s(8)
                            LabelText {
                                Layout.fillWidth: true
                                text: page.pendingOperation === "reset" ? page.t("confirm_reset")
                                    : page.t(page.selectedApp && page.selectedApp.linkKind === "profile" ? (page.selectedApp.id === "gtk" ? "confirm_gtk" : "confirm_profile")
                                        : page.selectedApp && page.selectedApp.linkKind === "json" ? "confirm_json"
                                        : page.selectedApp && page.selectedApp.linkKind === "file" ? "confirm_file" : "confirm_config")
                                      + "\n" + (page.pendingProfile || (page.selectedApp ? page.selectedApp.config : ""))
                                wrapMode: Text.WrapAnywhere
                            }
                            RowLayout {
                                ActionButton {
                                    buttonText: page.t("cancel")
                                    onClicked: page.clearConfirmation()
                                }
                                ActionButton {
                                    buttonText: page.t("confirm")
                                    accentColor: ThemeBackend.mauve
                                    textColor: ThemeBackend.crust
                                    onClicked: {
                                        AppTheming.run(page.pendingOperation, page.pendingId, page.pendingProfile);
                                        page.clearConfirmation();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
