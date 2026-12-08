import QtQuick
import "../../../"
import "ClockParts.js" as ClockParts

Item {
    id: root
    property var widget: null
    property bool vertical: false
    readonly property bool compact: widget ? widget.isCompact : false
    readonly property bool showDate: widget ? widget.showDate : true
    readonly property string timeText: widget ? String(widget.timeStr || "") : "14:28"
    readonly property string fullDate: widget ? String(widget.fullDateStr || widget.dateStr || "") : "18 Sep"
    readonly property string dayText: widget && widget.dayStr !== undefined ? String(widget.dayStr) : "18"
    readonly property color fill: compact ? Qt.lighter(ThemeBackend.blue, 1.1) : ThemeBackend.blue
    readonly property color ink: ClockParts.darkInk(fill.r, fill.g, fill.b) ? "#000000" : "#ffffff"
    function s(value) { return widget ? widget.s(value) : value; }

    implicitWidth: capsule.width
    implicitHeight: capsule.height

    // The enclosing TimeDateFace owns calendar activation; no competing MouseArea.
    Rectangle {
        id: capsule
        anchors.centerIn: parent
        width: root.vertical ? root.s(root.compact ? 26 : 30) : content.implicitWidth + root.s(16)
        height: root.vertical ? content.implicitHeight + root.s(12) : Math.max(root.s(root.compact ? 22 : 26), content.implicitHeight + root.s(6))
        radius: Math.min(width, height) / 2
        color: root.fill

        Loader {
            id: content
            anchors.centerIn: parent
            sourceComponent: root.vertical ? verticalContent : horizontalContent
        }
    }

    Component {
        id: horizontalContent
        Row {
            spacing: root.s(6)
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.timeText
                textFormat: Text.PlainText
                font.family: ThemeBackend.fontFamily
                font.pixelSize: root.s(root.compact ? 12 : 14)
                font.weight: Font.Black
                color: root.ink
            }
            Rectangle {
                visible: root.showDate && root.fullDate !== ""
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(1, root.s(1))
                height: root.s(12)
                color: Qt.alpha(root.ink, 0.4)
            }
            Text {
                visible: root.showDate && root.fullDate !== ""
                anchors.verticalCenter: parent.verticalCenter
                text: root.fullDate
                textFormat: Text.PlainText
                font.family: ThemeBackend.fontFamily
                font.pixelSize: root.s(10)
                font.weight: Font.Bold
                color: root.ink
            }
        }
    }
    Component {
        id: verticalContent
        Column {
            spacing: root.s(2)
            Repeater {
                model: ClockParts.verticalParts(root.timeText)
                delegate: Text {
                    required property string modelData
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: capsule.width - root.s(6)
                    text: modelData
                    textFormat: Text.PlainText
                    horizontalAlignment: Text.AlignHCenter
                    font.family: ThemeBackend.fontFamily
                    font.pixelSize: root.s(root.compact ? 12 : 13)
                    font.weight: Font.Black
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: Math.max(1, root.s(7))
                    elide: Text.ElideRight
                    color: root.ink
                }
            }
            Rectangle {
                visible: root.showDate
                anchors.horizontalCenter: parent.horizontalCenter
                width: root.s(12)
                height: Math.max(1, root.s(1))
                color: Qt.alpha(root.ink, 0.4)
            }
            Text {
                visible: root.showDate
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.dayText
                textFormat: Text.PlainText
                font.family: ThemeBackend.fontFamily
                font.pixelSize: root.s(10)
                font.weight: Font.Bold
                color: root.ink
            }
        }
    }
}
