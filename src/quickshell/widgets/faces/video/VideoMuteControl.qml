import QtQuick
import "../../../reusables"
import "../../../"

Toggle {
    id: control
    property var redactor
    property var widgetData
    property var proxy
    buttonText: I18n.t("widgets.settings.muted", "Muted")
    checked: widgetData && widgetData.muted !== undefined ? widgetData.muted : true
    accentColor: ThemeBackend.mauve
    baseColor: ThemeBackend.surface0
    textColor: ThemeBackend.text
    onToggled: checked => {
        if (redactor && proxy) redactor.setWidgetProperty("muted", checked, proxy.wId);
    }
}
