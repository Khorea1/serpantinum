import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../"

Rectangle {
    id: card
    required property var tab
    required property real tileWidth
    required property var modelData
    width: tileWidth
    implicitHeight: body.implicitHeight + tab.rootObj.s(24)
    height: implicitHeight
    radius: ThemeBackend.borderRadius
    color: ThemeBackend.surface0

    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: card.tab.rootObj.s(12)
        spacing: card.tab.rootObj.s(8)
        Text {
            Layout.fillWidth: true
            text: String(card.modelData.name || card.modelData.id)
            textFormat: Text.PlainText
            color: ThemeBackend.text
            font.family: ThemeBackend.fontFamily
            font.pixelSize: card.tab.rootObj.s(14)
            font.bold: true
            wrapMode: Text.WordWrap
        }
        Text {
            visible: !!card.modelData.created
            text: new Date(card.modelData.created || 0).toLocaleDateString(Qt.locale(I18n.qtLocaleName), Locale.ShortFormat)
            color: ThemeBackend.subtext0
            font.family: ThemeBackend.fontFamily
            font.pixelSize: card.tab.rootObj.s(11)
        }
        Flow {
            Layout.fillWidth: true
            spacing: card.tab.rootObj.s(8)
            Button { text: I18n.t("guide.general.presets.confirm.apply", "Apply"); onClicked: card.tab.requestApply(card.modelData) }
            Button { text: I18n.t("guide.general.presets.export.button", "Export"); onClicked: card.tab.exportPreset(card.modelData) }
            Button { text: I18n.t("guide.general.presets.share.button", "Share"); onClicked: card.tab.sharePreset(card.modelData) }
            Button { text: I18n.t("guide.general.presets.delete", "Delete"); onClicked: card.tab.deletePreset(card.modelData) }
        }
    }
}
