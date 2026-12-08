import QtQuick
import QtQuick.Controls
import "../../"
import "../../widgets"
import "../../reusables"

Item {
    id: view
    property string scope: "screen"
    property var ctx: null
    property var passwordItem: null
    property var passwordHost: null
    property bool asyncFaces: false
    property string statusText: I18n.t("lock.status.locked")
    property string keyboardLayout: ""
    property string batteryText: ""
    property bool isDesktop: true
    property real referenceWidth: width
    property real referenceHeight: height
    readonly property real scaleX: referenceWidth > 0 ? width / referenceWidth : 1
    readonly property real scaleY: referenceHeight > 0 ? height / referenceHeight : 1
    signal switchKeyboard()

    function widgetType(type) { return type === "clock" ? "time" : (type.indexOf("widget:") === 0 ? type.slice(7) : ""); }
    function defaultSize(type) {
        let key = widgetType(type);
        if (key) return WidgetRegistry.defaultSize(key);
        if (type === "avatar") return { w: 200, h: 200 };
        if (type === "notifications") return { w: 400, h: 440 };
        return { w: type === "password" ? 380 : 180, h: 44 };
    }

    Repeater {
        model: LockLayoutStore.modelFor(view.scope)
        Item {
            id: slot
            required property var modelData
            readonly property string type: modelData.itype
            readonly property string variant: modelData.ivariant || ""
            readonly property string key: view.widgetType(type)
            readonly property var defaults: view.defaultSize(type)
            readonly property bool automatic: !(modelData.iw > 0 && modelData.ih > 0)
            width: Math.min(view.width, Math.max(type === "password" ? 160 : 0, (modelData.iw > 0 ? modelData.iw : defaults.w) * view.scaleX))
            height: Math.min(view.height, Math.max(type === "password" ? 44 : 0, (modelData.ih > 0 ? modelData.ih : defaults.h) * view.scaleY))
            x: Math.max(0, Math.min(view.width - width, modelData.ix * view.scaleX - (automatic ? width / 2 : 0)))
            y: Math.max(0, Math.min(view.height - height, modelData.iy * view.scaleY - (automatic ? height / 2 : 0)))
            z: type === "password" ? 1 : 0
            opacity: type === "password" ? 1 : modelData.iopacity
            rotation: type === "password" ? 0 : modelData.irotation
            visible: type !== "fingerprint" && !(type === "battery" && view.isDesktop)

            Image {
                anchors.fill: parent
                visible: source !== ""
                source: slot.modelData.iimage ? "file://" + slot.modelData.iimage : ""
                sourceSize: Qt.size(1600, 1600)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
            Loader {
                anchors.fill: parent
                active: slot.key !== ""
                asynchronous: view.asyncFaces
                source: active ? WidgetRegistry.faceFile(slot.key, slot.variant) : ""
                enabled: false
                onLoaded: {
                    let allowed = ["showSeconds", "use12h", "showDate", "fontScale", "showTitle", "showArtist", "showAlbum", "showText", "showIcon", "showForecast", "showWind", "showHumidity", "showFeelsLike", "showDescription", "cornerRadius"];
                    allowed.forEach(function(key) {
                        if (slot.modelData[key] !== undefined && item[key] !== undefined) item[key] = slot.modelData[key];
                    });
                    ["imagePath", "wImagePath", "path"].forEach(function(key) {
                        if (item[key] !== undefined) item[key] = slot.modelData.iimage || "";
                    });
                }
            }
            Loader {
                anchors.fill: parent
                active: slot.key === "" && slot.type !== "password" && slot.type !== "fingerprint"
                sourceComponent: slot.type === "avatar" ? avatar : (slot.type === "notifications" ? notifications : pill)
            }
            Item {
                id: passwordContainer
                anchors.fill: parent
                visible: slot.type === "password"
                Component.onCompleted: {
                    if (slot.type === "password" && view.scope === "panel") view.passwordHost = passwordContainer;
                }
                Component.onDestruction: {
                    if (view.passwordHost === passwordContainer) view.passwordHost = null;
                }
                Text {
                    anchors.centerIn: parent
                    visible: slot.type === "password" && !view.passwordItem
                    text: I18n.t("lock.status.enter_pin")
                    color: ThemeBackend.text
                    font.family: ThemeBackend.fontFamily
                }
            }
            Component {
                id: avatar
                ImageBox {
                    size: Math.min(width, height)
                    source: view.ctx ? view.ctx.faceIconPath : ""
                    cornerRadius: slot.variant === "rounded" ? ThemeBackend.borderRadius : size / 2
                    imageRadius: cornerRadius
                    backgroundColor: ThemeBackend.surface1
                }
            }
            Component {
                id: notifications
                NotificationBox {
                    rootContext: view.ctx
                    baseColor: ThemeBackend.surface0
                    cornerRadius: ThemeBackend.borderRadius
                }
            }
            Component {
                id: pill
                Button {
                    text: slot.type === "user" ? (view.ctx ? view.ctx.currentUser : "") : (slot.type === "lockstatus" ? view.statusText : (slot.type === "keyboard" ? view.keyboardLayout : view.batteryText))
                    onClicked: { if (slot.type === "keyboard") view.switchKeyboard(); }
                    background: Rectangle { color: slot.variant === "plain" || slot.variant === "text" ? "transparent" : ThemeBackend.surface0; radius: ThemeBackend.borderRadius }
                    contentItem: Text {
                        text: parent.text
                        textFormat: Text.PlainText
                        color: ThemeBackend.text
                        font.family: ThemeBackend.fontFamily
                        font.pixelSize: Scaler.s(14)
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
