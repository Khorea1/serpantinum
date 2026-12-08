import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import "../../"
import "CalculatorEngine.js" as Engine

Item {
    id: root
    property int requestedLayoutTemplate: 1
    property string safeActiveEdge: typeof activeEdge !== "undefined" ? activeEdge : "left"
    function s(v) { return typeof scaleFunc === "function" ? scaleFunc(v) : v; }
    readonly property bool horizontal: safeActiveEdge === "top" || safeActiveEdge === "bottom"
    property real preferredWidth: horizontal ? s(430) : s(360)
    property real preferredExtraLength: horizontal ? s(360) : s(430)
    readonly property bool hasInputFocus: input.activeFocus
    property var interceptedShortcuts: hasInputFocus ? ["Return", "Enter", "Left", "Right", "Up", "Down"] : []
    property string angleMode: "deg"
    property string result: ""
    property string errorCode: ""
    property var history: []

    function calculate() {
        try {
            result = Engine.format(Engine.evaluate(input.text, angleMode));
            errorCode = "";
            history = [{ expression: input.text, result: result }].concat(history).slice(0, 12);
        } catch (e) {
            result = "";
            errorCode = ["syntax", "domain", "div0"].includes(e.message) ? e.message : "syntax";
        }
    }
    function insertToken(token) {
        if (input.selectedText) input.remove(input.selectionStart, input.selectionEnd);
        if (input.text.length + token.length <= input.maximumLength) input.insert(input.cursorPosition, token);
        input.forceActiveFocus();
    }
    function copyResult() { if (result) Quickshell.execDetached(["wl-copy", "--", result]); }

    Item {
        anchors.centerIn: parent
        width: root.horizontal ? parent.height : parent.width
        height: root.horizontal ? parent.width : parent.height
        rotation: root.safeActiveEdge === "right" ? 180 : root.safeActiveEdge === "bottom" ? 90 : root.safeActiveEdge === "top" ? -90 : 0
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.s(10)
            spacing: root.s(5)
            RowLayout {
                Layout.fillWidth: true
                Text { Layout.fillWidth: true; text: I18n.t("quickactions.tabs.calculator"); color: ThemeBackend.text; font.family: ThemeBackend.fontFamily; font.bold: true; font.pixelSize: root.s(16) }
                Button { focusPolicy: Qt.NoFocus; text: root.angleMode.toUpperCase(); onClicked: { root.angleMode = root.angleMode === "deg" ? "rad" : "deg"; root.result = ""; root.errorCode = ""; } }
            }
            TextField {
                id: input
                Layout.fillWidth: true
                maximumLength: 512
                placeholderText: "2 + sqrt(9)"
                color: ThemeBackend.text
                font.family: ThemeBackend.fontFamily
                font.pixelSize: root.s(19)
                selectByMouse: true
                background: Rectangle { color: ThemeBackend.surface0; radius: ThemeBackend.borderRadius }
                onTextChanged: { root.result = ""; root.errorCode = ""; }
                onAccepted: root.calculate()
            }
            RowLayout {
                Layout.fillWidth: true
                Text {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.errorCode ? I18n.t("quickactions.calculator.error." + root.errorCode) : root.result
                    color: root.errorCode ? ThemeBackend.red : ThemeBackend.mauve
                    font.pixelSize: root.s(18)
                }
                Button { focusPolicy: Qt.NoFocus; text: I18n.t("quickactions.calculator.copy"); enabled: root.result !== ""; onClicked: root.copyResult() }
            }
            GridLayout {
                columns: 5
                Layout.fillWidth: true
                columnSpacing: root.s(4)
                rowSpacing: root.s(4)
                Repeater {
                    model: ["sin(", "cos(", "tan(", "sqrt(", "log(", "(", ")", "π", "^", "!", "7", "8", "9", "÷", "C", "4", "5", "6", "×", "⌫", "1", "2", "3", "−", "%", "0", ".", "e", "+", "="]
                    delegate: Button { focusPolicy: Qt.NoFocus;
                        id: keyButton
                        required property string modelData
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        Layout.preferredHeight: root.s(30)
                        text: modelData
                        contentItem: Text { text: keyButton.text; color: ThemeBackend.text; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; font.pixelSize: root.s(14) }
                        background: Rectangle { radius: ThemeBackend.borderRadius; color: keyButton.down ? ThemeBackend.surface2 : ThemeBackend.surface0 }
                        onClicked: {
                            if (modelData === "=") root.calculate();
                            else if (modelData === "C") input.clear();
                            else if (modelData === "⌫") { if (input.selectedText) input.remove(input.selectionStart, input.selectionEnd); else if (input.cursorPosition > 0) input.remove(input.cursorPosition - 1, input.cursorPosition); }
                            else root.insertToken(modelData);
                        }
                    }
                }
            }
            ListView {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                model: root.history
                delegate: ItemDelegate {
                    id: historyRow
                    focusPolicy: Qt.NoFocus
                    required property var modelData
                    width: ListView.view.width
                    text: modelData.expression + " = " + modelData.result
                    contentItem: Text { text: historyRow.text; color: ThemeBackend.subtext0; elide: Text.ElideRight; font.pixelSize: root.s(12) }
                    onClicked: input.text = modelData.result
                }
            }
        }
    }
}
