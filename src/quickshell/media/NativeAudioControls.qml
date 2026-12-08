import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../"
import "../reusables"

Item {
    id: panel
    required property var audioState
    required property bool available
    signal controlRequested(string control, string value)

    ColumnLayout {
        anchors.fill: parent
        spacing: Scaler.s(6)

        RowLayout {
            Layout.fillWidth: true
            Repeater {
                model: [
                    { key: "dynamic", command: "dyneq" },
                    { key: "bypass", command: "bypass" },
                    { key: "mono", command: "mono" },
                    { key: "swap", command: "swap" }
                ]
                delegate: ClickButton {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: Scaler.s(32)
                    cornerRadius: ThemeBackend.borderRadius
                    buttonText: I18n.t("music.native_audio." + modelData.key)
                    textFontSize: Scaler.s(11)
                    enabled: panel.available && (modelData.key !== "dynamic" || panel.audioState.dynamicSupported === true)
                    accentColor: panel.audioState[modelData.key] === true ? ThemeBackend.mauve : ThemeBackend.surface0
                    textColor: panel.audioState[modelData.key] === true ? ThemeBackend.base : ThemeBackend.text
                    onClicked: panel.controlRequested(modelData.command, panel.audioState[modelData.key] === true ? "0" : "1")
                }
            }
        }

        Label {
            text: I18n.t("music.native_audio.balance") + ": " + Math.round((Number(panel.audioState.balance) || 0) * 100) + "%"
            color: ThemeBackend.text
            font.family: ThemeBackend.fontFamily
            font.pixelSize: Scaler.s(12)
        }
        Slider {
            id: balanceSlider
            Layout.fillWidth: true
            from: -1
            to: 1
            stepSize: 0.05
            enabled: panel.available
            property bool dirty: false
            Component.onCompleted: value = Number(panel.audioState.balance) || 0
            // Send only on release; keyboard changes use moved when not pressed.
            onPressedChanged: {
                if (!pressed) {
                    if (dirty && enabled) panel.controlRequested("balance", String(value));
                    dirty = false;
                }
            }
            onMoved: {
                if (pressed) dirty = true;
                else if (enabled) panel.controlRequested("balance", String(value));
            }
            Connections {
                target: panel
                function onAudioStateChanged() {
                    if (!balanceSlider.pressed) balanceSlider.value = Number(panel.audioState.balance) || 0;
                }
            }
            Connections {
                target: panel
                function onAvailableChanged() {
                    if (panel.available && !balanceSlider.pressed) balanceSlider.value = Number(panel.audioState.balance) || 0;
                }
            }
        }
        Label {
            text: I18n.t("music.native_audio.dynamics")
            color: ThemeBackend.text
            font.family: ThemeBackend.fontFamily
            font.pixelSize: Scaler.s(12)
        }
        RowLayout {
            Layout.fillWidth: true
            Repeater {
                model: ["off", "balanced", "night"]
                delegate: ClickButton {
                    required property string modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: Scaler.s(30)
                    cornerRadius: ThemeBackend.borderRadius
                    buttonText: I18n.t("music.native_audio." + modelData)
                    textFontSize: Scaler.s(11)
                    enabled: panel.available
                    accentColor: panel.audioState.dynamics === modelData ? ThemeBackend.mauve : ThemeBackend.surface0
                    textColor: panel.audioState.dynamics === modelData ? ThemeBackend.base : ThemeBackend.text
                    onClicked: panel.controlRequested("dynamics", modelData)
                }
            }
        }
        Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            text: I18n.t("music.native_audio.dsp_hint")
            color: ThemeBackend.subtext0
            font.family: ThemeBackend.fontFamily
            font.pixelSize: Scaler.s(11)
        }
        Item { Layout.fillHeight: true }
    }
}
