.pragma library

function niriWindows(state) {
    return Object.values(state.windows).map(win => {
        let ws = state.workspaces[win.workspace_id];
        return { nativeId: win.id, appId: win.app_id || "", title: win.title || "",
            workspace: ws ? ws.idx - 1 : -1, workspaceLabel: ws ? String(ws.idx) : "",
            output: ws ? ws.output || "" : "", focused: !!win.is_focused, fullscreen: false, native: null };
    });
}

function normalize(windows, compositor, resolve) {
    return windows.map(win => {
        let desktopId = resolve(win.appId);
        return Object.assign({}, win, { id: compositor + ":" + win.nativeId,
            desktopId: desktopId, groupKey: desktopId || ("win:" + compositor + ":" + win.nativeId) });
    });
}

function groupWindows(windows) {
    let groups = Object.create(null);
    for (let win of windows) {
        let group = groups[win.groupKey];
        if (!group) group = groups[win.groupKey] = { windows: [], count: 0, focused: false, activeWindow: null };
        group.windows.push(win);
        group.count++;
        group.focused = group.focused || win.focused;
        if (!group.activeWindow || win.focused) group.activeWindow = win;
    }
    return groups;
}

function nextWindow(group) {
    if (!group || !group.windows.length) return null;
    let focused = group.windows.findIndex(win => win.focused);
    return group.windows[focused < 0 ? 0 : (focused + 1) % group.windows.length];
}

function commandFor(compositor, action, nativeId) {
    if ((compositor === "niri" || compositor === "sway") && (!Number.isSafeInteger(nativeId) || nativeId < 0)) return null;
    if (compositor === "niri") return ["niri", "msg", "action", action === "close" ? "close-window" : "focus-window", "--id", String(nativeId)];
    if (compositor === "sway") return ["swaymsg", "[con_id=" + nativeId + "] " + (action === "close" ? "kill" : "focus")];
    return null;
}

function fullscreenFor(windows, output, activeIndex) {
    return windows.some(win => win.fullscreen && win.visible !== false &&
        (win.globalFullscreen || (win.output === output &&
            ((activeIndex >= 0 && win.workspace === activeIndex) || (win.workspace < 0 && win.visible === true)))));
}
