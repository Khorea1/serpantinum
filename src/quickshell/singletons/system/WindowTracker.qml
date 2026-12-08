pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../../"
import "WindowTrackerModel.js" as Model

Item {
    id: root
    property int subscribers: 0
    readonly property bool active: subscribers > 0
    readonly property string compositor: NiriState.isNiri ? "niri" : (SwayState.isSway ? "sway" : (SystemInfo.desktopEnv.toLowerCase().indexOf("hyprland") !== -1 ? "hyprland" : "wayland"))
    readonly property var windows: {
        if (!active) return [];
        let list;
        if (compositor === "niri") list = Model.niriWindows(NiriState.state);
        else if (compositor === "sway") list = SwayState.windows;
        else list = collectNativeWindows();
        return Model.normalize(list, compositor, app => AppMatcher.resolve(app));
    }
    readonly property var groups: Model.groupWindows(windows)
    readonly property var focusedWindow: windows.find(win => win.focused) || null

    function subscribe() {
        if (subscribers++ === 0) {
            NiriState.subscribe();
            SwayState.subscribe();
        }
    }
    function unsubscribe() {
        if (subscribers === 0) return;
        if (--subscribers === 0) {
            NiriState.unsubscribe();
            SwayState.unsubscribe();
        }
    }

    function collectNativeWindows() {
        let hypr = compositor === "hyprland";
        let source = hypr ? Hyprland.toplevels.values : ToplevelManager.toplevels.values;
        return source.map(top => {
            let native = hypr ? top.wayland : top;
            let ipc = hypr ? top.lastIpcObject || {} : {};
            let ws = hypr ? top.workspace : null;
            let monitor = hypr ? top.monitor : null;
            let screens = native ? native.screens : [];
            return { nativeId: hypr ? top.address : String(top), native: native,
                appId: (native && native.appId) || ipc["class"] || ipc.initialClass || "",
                title: (native && native.title) || top.title || ipc.title || "",
                focused: !!((native && native.activated) || (hypr && Hyprland.activeToplevel === top)),
                fullscreen: !!((native && native.fullscreen) || Number(ipc.fullscreen) > 0),
                workspace: ws && ws.id > 0 ? ws.id - 1 : -1,
                workspaceLabel: ws ? ws.name || String(ws.id) : "",
                output: monitor ? monitor.name : (screens && screens.length ? screens[0].name : "") };
        });
    }

    function groupForApp(desktopId) { return groups[AppMatcher.resolve(desktopId)] || null; }
    function activateApp(desktopId) {
        let win = Model.nextWindow(groupForApp(desktopId));
        if (!win) return false;
        focusWindow(win);
        return true;
    }
    function focusWindow(win) { dispatch(win, "focus"); }
    function close(win) { dispatch(win, "close"); }
    function dispatch(win, action) {
        if (!win) return;
        if (compositor === "hyprland") {
            let address = String(win.nativeId).replace(/^address:/, "");
            if (!address.startsWith("0x")) address = "0x" + address;
            if (Hyprland.usingLua !== false) {
                Hyprland.dispatch(action === "close" ? 'hl.dsp.window.close({ window = "address:' + address + '" })' : 'hl.dsp.focus({ window = "address:' + address + '" })');
            } else Hyprland.dispatch((action === "close" ? "closewindow" : "focuswindow") + " address:" + address);
        } else if (compositor === "niri" || compositor === "sway") {
            let command = Model.commandFor(compositor, action, win.nativeId);
            if (command) Quickshell.execDetached(command);
        } else if (win.native) {
            if (action === "close") win.native.close();
            else win.native.activate();
        }
    }

    function fullscreenFor(screen) {
        if (!screen) return false;
        let output = screen.name;
        let index = -1;
        if (compositor === "sway") index = SwayState.activeIndexFor(output);
        else if (compositor === "hyprland") {
            let monitor = Hyprland.monitors.values.find(mon => mon.name === output);
            if (monitor && monitor.activeWorkspace) {
                if (monitor.activeWorkspace.hasFullscreen) return true;
                index = monitor.activeWorkspace.id - 1;
            }
        }
        if ((compositor === "sway" || compositor === "hyprland") && Model.fullscreenFor(windows, output, index)) return true;
        let top = ToplevelManager.activeToplevel;
        return !!(top && top.fullscreen && (!top.screens || top.screens.length === 0 || top.screens.indexOf(screen) !== -1));
    }
}
