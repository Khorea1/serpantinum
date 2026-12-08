pragma Singleton
import QtQuick
import "SurfaceState.js" as State

QtObject {
    id: root
    property var windows: Object.create(null)

    function registerWindow(kind, screenName, window) {
        const next = State.replaceWindow(root.windows, kind, screenName, window);
        if (next !== root.windows) root.windows = next;
    }

    function unregisterWindow(kind, screenName, window) {
        const next = State.removeWindow(root.windows, kind, screenName, window);
        if (next !== root.windows) root.windows = next;
    }

    function windowOf(kind, screenName) {
        return State.windowOf(root.windows, kind, screenName);
    }

    function barHidden(screen, fallback) {
        return State.barHidden(windowOf("bars", screen ? screen.name : ""), fallback);
    }

    function dockLength(screen, fallback) {
        return State.dockLength(windowOf("docks", screen ? screen.name : ""), fallback);
    }

    function barStyle(config) {
        return State.barStyle(config);
    }

    function popupAxis(extent, size, target, perpendicular, alignFar, solid, barHeight, margin, edgeBound, centerOffset) {
        return State.popupAxis(extent, size, target, perpendicular, alignFar, solid, barHeight, margin, edgeBound, centerOffset);
    }
}
