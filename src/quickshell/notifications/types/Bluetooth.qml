import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../"
import "../"

Notification {
    id: faceRoot
    styleType: "default"
    fullSummary: model ? (model.summary || I18n.t("network.tabs.bluetooth", "Bluetooth")) : I18n.t("network.tabs.bluetooth", "Bluetooth")
    fullBody: model ? (model.body || "") : ""
    accentColor: ThemeBackend.blue
    expanded: true
    overrideClick: true

    onCardClicked: {
        if (!expanded) expanded = true;
    }

    iconArea: [
        Item {
            anchors.fill: parent
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: Qt.alpha(faceRoot.accentColor, 0.15)
            }
            Text {
                anchors.centerIn: parent
                text: "󰂯"
                font.family: ThemeBackend.iconFont
                font.pixelSize: s(22)
                color: faceRoot.accentColor
            }
        }
    ]

    headerArea: [
        Text {
            Layout.fillWidth: true
            horizontalAlignment: I18n.textAlignment
            text: I18n.t("network.tabs.bluetooth", "Bluetooth")
            font.family: ThemeBackend.fontFamily
            font.weight: Font.Bold
            font.pixelSize: s(11)
            color: faceRoot.titleAccentColor
            elide: Text.ElideRight
        }
    ]
}
