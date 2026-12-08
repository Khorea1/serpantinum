import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../"

Rectangle {
    id: card
    required property var rootObj
    required property real tileWidth
    property string title: ""
    property string subtitle: ""
    property string previewSource: ""
    property bool showStar: false
    property bool starred: false
    default property alias actions: actionRow.data
    signal starClicked()
    signal clicked()

    width: tileWidth
    height: body.implicitHeight + rootObj.s(16)
    radius: ThemeBackend.borderRadius
    color: ThemeBackend.surface0
    ColumnLayout {
        id: body
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: card.rootObj.s(8)
        spacing: card.rootObj.s(8)
        Button {
            id: applyButton
            Layout.fillWidth: true
            Layout.preferredHeight: width * 9 / 16
            text: I18n.t("guide.general.presets.confirm.apply", "Apply") + " " + card.title
            Accessible.name: text
            onClicked: card.clicked()
            contentItem: Item {
                Image {
                    id: preview
                    anchors.fill: parent
                    source: card.previewSource
                    sourceSize: Qt.size(800, 450)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                    cache: false
                }
                Text {
                    anchors.centerIn: parent
                    visible: preview.status !== Image.Ready
                    text: I18n.t("guide.general.presets.confirm.apply", "Apply")
                    color: ThemeBackend.text
                    font.family: ThemeBackend.fontFamily
                    font.pixelSize: card.rootObj.s(13)
                }
            }
            background: Rectangle {
                color: ThemeBackend.mantle
                border.width: applyButton.visualFocus ? 2 : 0
                border.color: ThemeBackend.text
                radius: ThemeBackend.borderRadius
            }
        }
        Text {
            Layout.fillWidth: true
            text: card.title
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            font.family: ThemeBackend.fontFamily
            font.pixelSize: card.rootObj.s(13)
            font.bold: true
            color: ThemeBackend.text
        }
        Text {
            Layout.fillWidth: true
            visible: text !== ""
            text: card.subtitle
            textFormat: Text.PlainText
            wrapMode: Text.WordWrap
            font.family: ThemeBackend.fontFamily
            font.pixelSize: card.rootObj.s(11)
            color: ThemeBackend.subtext0
        }
        RowLayout {
            Layout.fillWidth: true
            CheckBox {
                visible: card.showStar
                checked: card.starred
                text: I18n.t("guide.general.presets.community.favorite", "Favorite")
                onClicked: card.starClicked()
            }
            Item { Layout.fillWidth: true }
            Row { id: actionRow; spacing: card.rootObj.s(4) }
        }
    }
}
