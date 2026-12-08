import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../"

GuideModal {
    id: dialog
    title: I18n.t("guide.general.presets.confirm.title", "Apply preset?")
    property var preset: null
    property int remaining: 0
    signal confirmed(var preset, bool dontShowAgain)

    function openFor(value) {
        preset = value;
        skip.checked = false;
        remaining = 3;
        countdown.restart();
        open();
    }
    onClosed: countdown.stop()
    Timer {
        id: countdown
        interval: 1000
        repeat: true
        onTriggered: { dialog.remaining--; if (dialog.remaining <= 0) stop(); }
    }
    Text {
        Layout.fillWidth: true
        text: I18n.t("guide.general.presets.community.apply_notice", "Applying replaces visual settings and widgets. Save your current setup first if you want to restore it.")
        color: ThemeBackend.subtext0
        font.family: ThemeBackend.fontFamily
        font.pixelSize: dialog.s(13)
        wrapMode: Text.WordWrap
    }
    CheckBox {
        id: skip
        Layout.fillWidth: true
        text: I18n.t("guide.general.presets.confirm.dont_show", "Do not show me this again")
    }
    Button {
        Layout.alignment: Qt.AlignRight
        enabled: dialog.remaining === 0
        text: I18n.t("guide.general.presets.confirm.apply", "Apply") + (dialog.remaining > 0 ? " (" + dialog.remaining + ")" : "")
        onClicked: {
            let value = dialog.preset;
            let dontShow = skip.checked;
            dialog.close();
            dialog.confirmed(value, dontShow);
        }
    }
}
