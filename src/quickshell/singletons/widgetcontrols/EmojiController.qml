pragma Singleton
import QtQuick
import Quickshell
import "../../"

Item {
    id: controller

    property bool isVisible: false
    property var screen: null

    // Optional requested tab when opening ("emoji" | "nerd" | "kaomoji").
    // Bumping requestNonce lets the widget react even if the same mode is
    // requested twice in a row (e.g. two IPC calls with the same arg).
    property string requestedMode: ""
    property int requestNonce: 0

    function getFocusedScreen() {
        return ScreenResolver.resolve(null);
    }

    function getScreen(scr) {
        return ScreenResolver.resolve(scr);
    }

    function show(scr, mode) {
        let target = getScreen(scr);
        if (!target) return;
        controller.screen = target;
        if (mode !== undefined && mode !== null && mode !== "") {
            controller.requestedMode = mode;
            controller.requestNonce++;
        }
        controller.isVisible = true;
    }

    function hide() {
        controller.isVisible = false;
    }

    function toggle(scr, mode) {
        let target = getScreen(scr);
        let resolved = target !== null && target !== undefined ? target : getFocusedScreen();

        if (controller.isVisible) {
            if (resolved !== undefined && resolved !== null && controller.screen !== resolved) {
                controller.screen = resolved;
                if (mode !== undefined && mode !== null && mode !== "") {
                    controller.requestedMode = mode;
                    controller.requestNonce++;
                }
            } else if (mode !== undefined && mode !== null && mode !== "") {
                controller.requestedMode = mode;
                controller.requestNonce++;
            } else {
                hide();
            }
        } else {
            show(resolved, mode);
        }
    }
}
