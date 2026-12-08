import QtQuick
import "../../"

Item {
    id: layout
    property var ctx: null
    property var passwordItem: null
    readonly property var passwordHost: panelView.item ? panelView.item.passwordHost : null
    property string statusText: I18n.t("lock.status.locked")
    property string keyboardLayout: ""
    property string batteryText: ""
    property bool isDesktop: true
    signal switchKeyboard()

    readonly property real scaleX: width / LockLayoutStore.refW
    readonly property real scaleY: height / LockLayoutStore.refH

    component LayoutLoader: Loader {
        id: loader
        property string viewScope: "screen"
        property real refW: LockLayoutStore.refW
        property real refH: LockLayoutStore.refH
        Component.onCompleted: setSource(Qt.resolvedUrl("LockLayoutView.qml"), {
            scope: viewScope,
            referenceWidth: Qt.binding(() => loader.refW),
            referenceHeight: Qt.binding(() => loader.refH),
            ctx: Qt.binding(() => layout.ctx),
            passwordItem: Qt.binding(() => layout.passwordItem),
            statusText: Qt.binding(() => layout.statusText),
            keyboardLayout: Qt.binding(() => layout.keyboardLayout),
            batteryText: Qt.binding(() => layout.batteryText),
            isDesktop: Qt.binding(() => layout.isDesktop)
        })
        Connections {
            target: loader.item
            function onSwitchKeyboard() { layout.switchKeyboard(); }
        }
    }

    LayoutLoader { anchors.fill: parent }

    Rectangle {
        id: panel
        width: Math.min(layout.width, Math.max(240, LockLayoutStore.panelW * layout.scaleX))
        height: Math.min(layout.height, Math.max(160, LockLayoutStore.panelH * layout.scaleY))
        x: Math.max(0, Math.min(layout.width - width, LockLayoutStore.panelX < 0 ? (layout.width - width) / 2 : LockLayoutStore.panelX * layout.scaleX))
        y: Math.max(0, Math.min(layout.height - height, LockLayoutStore.panelY < 0 ? (layout.height - height) / 2 : LockLayoutStore.panelY * layout.scaleY))
        radius: ThemeBackend.borderRadius * 1.5
        color: Qt.alpha(ThemeBackend.surface0, LockLayoutStore.panelOpacity)

        LayoutLoader {
            id: panelView
            anchors.fill: parent
            viewScope: "panel"
            refW: LockLayoutStore.panelW
            refH: LockLayoutStore.panelH
        }
    }
}
