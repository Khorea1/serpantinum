pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import "../../"
import "ScreenSelection.js" as Selection

QtObject {
    function resolve(preferred, fallback) {
        let focusedOutput = "";
        let activeScreen = null;
        let cursorScreen = null;
        if (NiriState.isNiri) {
            focusedOutput = Selection.focusedOutput(NiriState.state.workspaces);
        } else {
            try {
                if (Hyprland.focusedMonitor) focusedOutput = Hyprland.focusedMonitor.name;
                else if (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.monitor)
                    focusedOutput = Hyprland.focusedWorkspace.monitor.name;
            } catch (e) {}
        }
        try {
            let toplevel = ToplevelManager.activeToplevel;
            if (toplevel) activeScreen = Selection.screenList(toplevel.screens)[0] || null;
        } catch (e) {}
        try { cursorScreen = Quickshell.cursorScreen; } catch (e) {}
        return Selection.resolve(Quickshell.screens, preferred,
            [focusedOutput, activeScreen, cursorScreen, fallback]);
    }
}
