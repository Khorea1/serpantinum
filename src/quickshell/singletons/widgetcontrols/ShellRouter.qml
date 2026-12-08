pragma Singleton
import QtQuick
import Quickshell
import "../../"
import "OverlayRouting.js" as Routing
import "ScreenSelection.js" as Selection

// Standalone selectors only. Main retains its existing embedded panel lifecycle.
QtObject {
    function overlayControllers() {
        return { launcher: LauncherController, clipboard: ClipboardController,
            pickwindow: PickWindowController, emoji: EmojiController };
    }

    function closeDisconnected() {
        Routing.closeDisconnected(overlayControllers(), Selection.screenList(Quickshell.screens));
    }

    function handleOverlay(cmd, target, arg, screen, capture) {
        let id = Routing.overlayId(cmd, target);
        if (!id) return false;
        let verb = cmd === "close" || cmd === "open" ? cmd : "toggle";
        let controllers = overlayControllers();
        let resolved = verb === "close" ? null : ScreenResolver.resolve(screen);
        Routing.dispatch(controllers, id, verb, resolved, arg, capture);
        return true;
    }
}
