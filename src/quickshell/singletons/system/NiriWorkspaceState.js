.pragma library

function emptyState() {
    return { workspaces: {}, windows: {}, workspacesReady: false, windowsReady: false,
        keyboardLayouts: [], keyboardIndex: 0, keyboardReady: false };
}

function byId(items) {
    let result = {};
    for (let item of items) {
        if (item && Number.isInteger(item.id) && item.id >= 0) result[item.id] = item;
    }
    return result;
}

// The event stream starts with snapshots and then sends incremental changes.
function reduce(state, event) {
    if (!event || typeof event !== "object") return state;
    let p;
    let next = Object.assign({}, state);
    if ((p = event.WorkspacesChanged) && Array.isArray(p.workspaces)) {
        next.workspaces = byId(p.workspaces);
        next.workspacesReady = true;
    } else if ((p = event.WindowsChanged) && Array.isArray(p.windows)) {
        next.windows = byId(p.windows);
        next.windowsReady = true;
    } else if ((p = event.WorkspaceActivated)) {
        let target = state.workspaces[p.id];
        if (!target) return state;
        next.workspaces = {};
        for (let key of Object.keys(state.workspaces)) {
            let ws = state.workspaces[key];
            let changed = {};
            if (ws.output === target.output) {
                changed.is_active = ws.id === target.id;
                changed.is_focused = p.focused !== false && ws.id === target.id;
            } else if (p.focused !== false) {
                changed.is_focused = false;
            }
            next.workspaces[key] = Object.assign({}, ws, changed);
        }
    } else if ((p = event.WorkspaceActiveWindowChanged)) {
        let ws = state.workspaces[p.workspace_id];
        if (!ws) return state;
        next.workspaces = Object.assign({}, state.workspaces);
        next.workspaces[p.workspace_id] = Object.assign({}, ws, { active_window_id: p.active_window_id });
    } else if ((p = event.WindowOpenedOrChanged) && p.window && Number.isInteger(p.window.id)) {
        next.windows = Object.assign({}, state.windows);
        next.windows[p.window.id] = p.window;
        if (p.window.is_focused) {
            for (let key of Object.keys(next.windows)) {
                if (next.windows[key].id !== p.window.id && next.windows[key].is_focused)
                    next.windows[key] = Object.assign({}, next.windows[key], { is_focused: false });
            }
        }
    } else if ((p = event.WindowFocusChanged)) {
        next.windows = {};
        for (let key of Object.keys(state.windows)) {
            let win = state.windows[key];
            next.windows[key] = Object.assign({}, win, { is_focused: win.id === p.id });
        }
    } else if ((p = event.WindowUrgencyChanged) && state.windows[p.id]) {
        next.windows = Object.assign({}, state.windows);
        next.windows[p.id] = Object.assign({}, state.windows[p.id], { is_urgent: p.urgent });
    } else if ((p = event.WindowFocusTimestampChanged) && state.windows[p.id]) {
        next.windows = Object.assign({}, state.windows);
        next.windows[p.id] = Object.assign({}, state.windows[p.id], { focus_timestamp: p.focus_timestamp });
    } else if ((p = event.WindowLayoutsChanged) && Array.isArray(p.changes)) {
        next.windows = Object.assign({}, state.windows);
        for (let change of p.changes) {
            if (state.windows[change[0]])
                next.windows[change[0]] = Object.assign({}, state.windows[change[0]], { layout: change[1] });
        }
    } else if ((p = event.WindowClosed) && Number.isInteger(p.id)) {
        next.windows = Object.assign({}, state.windows);
        delete next.windows[p.id];
    } else if ((p = event.KeyboardLayoutsChanged) && p.keyboard_layouts && Array.isArray(p.keyboard_layouts.names)) {
        next.keyboardLayouts = p.keyboard_layouts.names;
        next.keyboardIndex = p.keyboard_layouts.current_idx || 0;
        next.keyboardReady = true;
    } else if ((p = event.KeyboardLayoutSwitched) && Number.isInteger(p.idx)) {
        next.keyboardIndex = p.idx;
    } else {
        return state;
    }
    return next;
}

function emptyOutput() {
    return { activeIndex: -1, occupied: {}, existing: {}, maxIndex: -1 };
}

function summarize(state) {
    let outputs = Object.create(null);
    let global = emptyOutput();
    let withWindows = {};
    for (let win of Object.values(state.windows)) {
        if (win.workspace_id !== undefined && win.workspace_id !== null)
            withWindows[win.workspace_id] = true;
    }
    let focused = -1;
    for (let ws of Object.values(state.workspaces)) {
        // Niri's workspace id is not its per-output index.
        if (!Number.isInteger(ws.idx) || ws.idx < 1) continue;
        let idx = ws.idx - 1;
        let name = ws.output || "";
        if (!outputs[name]) outputs[name] = emptyOutput();
        let local = outputs[name];
        let occupied = !!withWindows[ws.id] || (!state.windowsReady && ws.active_window_id !== null && ws.active_window_id !== undefined);
        for (let entry of [local, global]) {
            entry.existing[idx] = true;
            entry.maxIndex = Math.max(entry.maxIndex, idx);
            if (occupied) entry.occupied[idx] = true;
        }
        if (ws.is_active || ws.is_focused) local.activeIndex = idx;
        if (ws.is_focused) focused = idx;
        if (ws.is_active && global.activeIndex < 0) global.activeIndex = idx;
    }
    if (focused >= 0) global.activeIndex = focused;
    return { outputs: outputs, global: global };
}

function outputFor(summary, name) {
    return name ? (summary.outputs[name] || emptyOutput()) : summary.global;
}
