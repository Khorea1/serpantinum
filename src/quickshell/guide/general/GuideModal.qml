import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../"
import "../../reusables"

Popup {
    id: modal
    property var rootObj: null
    property string title: ""
    property real preferredWidth: s(480)
    property real cornerRadius: ThemeBackend.clampedBorderRadius
    property real contentSpacing: s(16)
    default property alias content: body.data

    function s(value) { return rootObj ? rootObj.s(value) : Scaler.s(value); }

    parent: rootObj || Overlay.overlay
    x: parent ? Math.max(0, (parent.width - width) / 2) : 0
    y: parent ? Math.max(0, (parent.height - height) / 2) : 0
    width: parent ? Math.min(parent.width - s(32), preferredWidth) : preferredWidth
    padding: s(20)
    modal: true
    dim: true
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    background: Rectangle { color: ThemeBackend.base; radius: modal.cornerRadius }
    contentItem: ColumnLayout {
        spacing: modal.contentSpacing
        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: modal.title
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                color: ThemeBackend.text
                font.family: ThemeBackend.fontFamily
                font.pixelSize: modal.s(16)
                font.bold: true
            }
            Button {
                text: I18n.t("guide.general.presets.confirm.cancel", "Cancel")
                onClicked: modal.close()
            }
        }
        ColumnLayout { id: body; Layout.fillWidth: true; spacing: modal.contentSpacing }
    }
}
