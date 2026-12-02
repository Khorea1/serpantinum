import QtQuick
import "../"

QtObject {
    id: root
    required property string kind
    required property var surface
    readonly property string screenName: surface && surface.screen ? surface.screen.name : ""
    property string registeredScreenName: ""
    property bool ready: false

    function updateRegistration() {
        if (!ready || registeredScreenName === screenName) return;
        if (registeredScreenName) SurfaceRegistry.unregisterWindow(kind, registeredScreenName, surface);
        registeredScreenName = screenName;
        if (registeredScreenName) SurfaceRegistry.registerWindow(kind, registeredScreenName, surface);
    }

    onScreenNameChanged: updateRegistration()
    Component.onCompleted: {
        ready = true;
        updateRegistration();
    }
    Component.onDestruction: {
        if (registeredScreenName) SurfaceRegistry.unregisterWindow(kind, registeredScreenName, surface);
    }
}
