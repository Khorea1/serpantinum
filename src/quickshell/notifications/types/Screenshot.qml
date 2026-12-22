import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import "../../"
import "../../reusables"
import "../"

Notification {
    id: faceRoot
    styleType: "screenshot"

    fullSummary: model ? (model.summary || I18n.t("notifications.types.screenshot.fallback_summary")) : ""
    fullBody: model && model.body !== "" ? model.body : I18n.t("notifications.types.screenshot.click_to_open")
    accentColor: ThemeBackend.mauve
    overrideClick: true

    function getImagePath() {
        var n = (model && model.notif) ? model.notif : (delegateWrapper ? delegateWrapper.realNotif : null);
        var p = "";
        if (n) {
            if (n.image) p = n.image.toString();
            else if (n.imagePath) p = n.imagePath;
            else if (n.appIcon) p = n.appIcon;
        }
        if (!p && model) {
            p = model.imagePath || model.image || model.iconPath || model.icon || "";
            if (typeof p === "object" && p && p.toString) p = p.toString();
        }
        return p ? p.toString() : "";
    }

    onCardClicked: {
        let p = getImagePath();
        var live = delegateWrapper ? delegateWrapper.realNotif : null;
        var folderAction = null;
        if (live && live.actions) {
            for (var a = 0; a < live.actions.length; a++) {
                if (String(live.actions[a].identifier).startsWith("open-folder:")) {
                    folderAction = live.actions[a];
                    break;
                }
            }
        }
        if (folderAction) {
            NotificationManager.invokeAction(live, folderAction.identifier);
        } else if (p !== "" && (p.startsWith("/") || p.startsWith("file://"))) {
            let filePath = p.startsWith("file://") ? p.replace("file://", "") : p;
            let folderPath = filePath.substring(0, filePath.lastIndexOf('/'));
            Quickshell.execDetached(["xdg-open", folderPath]);
        } else {
            var n = delegateWrapper ? delegateWrapper.realNotif : null;
            if (n && n.actions) {
                for (var i = 0; i < n.actions.length; i++) {
                    if (n.actions[i].identifier === "default") {
                        n.actions[i].invoke();
                        break;
                    }
                }
            }
        }
        doClose();
    }

    bgContent: [
        Item {
            anchors.fill: parent

            Rectangle {
                id: bgMask
                anchors.fill: parent
                radius: faceRoot.cardRadius
                color: "black"
                visible: false
            }

            Image {
                id: rawBgImg
                anchors.fill: parent
                source: {
                    let p = faceRoot.getImagePath();
                    if (!p || p === "") return "";
                    if (p.startsWith("file://") || p.startsWith("http://") || p.startsWith("https://") || p.startsWith("image://")) return p;
                    if (p.startsWith("/")) return "file://" + p;
                    return "image://icon/" + p;
                }
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: false
            }

            MultiEffect {
                anchors.fill: parent
                source: rawBgImg
                maskSource: bgMask
                maskEnabled: true
                opacity: rawBgImg.status === Image.Ready ? 0.22 : 0.0
                Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            }

            Rectangle {
                anchors.fill: parent
                radius: faceRoot.cardRadius
                gradient: Gradient {
                    orientation: Gradient.Vertical
                    GradientStop { position: 0.0; color: Qt.alpha(ThemeBackend.surface0, 0.45) }
                    GradientStop { position: 1.0; color: Qt.alpha(ThemeBackend.surface0, 0.65) }
                }
            }
        }
    ]

    iconArea: [
        Text {
            anchors.centerIn: parent
            text: "󰄀"
            font.family: "Iosevka Nerd Font"
            font.pixelSize: s(18)
            color: faceRoot.accentColor
        }
    ]

    headerArea: [
        Text {
            Layout.fillWidth: true
            text: model ? (model.displayName || model.appName || I18n.t("notifications.types.screenshot.badge")) : I18n.t("notifications.types.screenshot.badge")
            font.family: ThemeBackend.fontFamily
            font.weight: Font.Bold
            font.pixelSize: s(11)
            color: faceRoot.titleAccentColor
            Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
            elide: Text.ElideRight
        }
    ]
}
