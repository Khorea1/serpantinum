pragma Singleton
import QtQuick
import Quickshell
import "../../"

Item {
    id: controller

    property bool isVisible: false
    property bool captureMode: false
    property var screen: null

    function getFocusedScreen() {
        return ScreenResolver.resolve(null);
    }

    function getScreen(scr) {
        return ScreenResolver.resolve(scr);
    }

    function show(scr, capture) {
        let target = getScreen(scr);
        if (!target) return;
        controller.screen = target;
        controller.captureMode = capture === true;
        controller.isVisible = true;
    }

    function hide() {
        controller.isVisible = false;
        controller.captureMode = false;
    }

    function toggle(scr) {
        let target = getScreen(scr);
        let resolved = target !== null && target !== undefined ? target : getFocusedScreen();

        if (controller.isVisible) {
            if (controller.captureMode) {
                show(resolved);
                return;
            }
            if (resolved !== undefined && resolved !== null && controller.screen !== resolved) {
                controller.screen = resolved;
            } else {
                hide();
            }
        } else {
            show(resolved);
        }
    }
}
