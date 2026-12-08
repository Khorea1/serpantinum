.pragma library

function emptyState() {
    return { windows: [], outputs: Object.create(null), activeIndex: -1, ready: false };
}

function fromTree(tree) {
    let state = emptyState();
    state.ready = true;
    function visit(node, output, workspace, fullscreen) {
        if (node.type === "output") output = node.name === "__i3" ? "" : node.name;
        if (node.type === "workspace") {
            workspace = node;
            if (output) {
                let local = state.outputs[output];
                if (!local) local = state.outputs[output] = { activeIndex: -1, occupied: {}, maxIndex: -1 };
                let idx = node.num > 0 ? node.num - 1 : -1;
                local.maxIndex = Math.max(local.maxIndex, idx);
            }
        }
        fullscreen = Math.max(fullscreen, Number(node.fullscreen_mode) || 0);
        let children = (node.nodes || []).concat(node.floating_nodes || []);
        if ((node.app_id || node.window_properties || node.window || node.shell || node.pid) && children.length === 0) {
            let idx = workspace && workspace.num > 0 ? workspace.num - 1 : -1;
            let app = node.app_id || (node.window_properties && (node.window_properties.class || node.window_properties.instance)) || "";
            state.windows.push({ nativeId: node.id, appId: app, title: node.name || "", workspace: idx,
                workspaceLabel: workspace ? workspace.name : "", workspaceId: workspace ? workspace.id : null,
                output: output, focused: !!node.focused, fullscreen: fullscreen > 0, globalFullscreen: fullscreen === 2, native: null });
            if (output && idx >= 0) state.outputs[output].occupied[idx] = true;
            if (node.focused && output) {
                state.outputs[output].activeIndex = idx;
                state.outputs[output].activeWorkspaceId = workspace.id;
                state.activeIndex = idx;
            }
        }
        if (node.type === "output" && output) {
            let current = children.find(child => child.type === "workspace" &&
                (node.current_workspace ? child.name === node.current_workspace : node.focus && child.id === node.focus[0]));
            if (current) {
                if (!state.outputs[output]) state.outputs[output] = { activeIndex: -1, occupied: {}, maxIndex: -1 };
                state.outputs[output].activeIndex = current.num > 0 ? current.num - 1 : -1;
                state.outputs[output].activeWorkspaceId = current.id;
            }
        }
        if (node.type === "workspace" && node.focused && output) {
            state.outputs[output].activeIndex = node.num > 0 ? node.num - 1 : -1;
            state.outputs[output].activeWorkspaceId = node.id;
            state.activeIndex = state.outputs[output].activeIndex;
        }
        for (let child of children) visit(child, output, workspace, fullscreen);
    }
    visit(tree, "", null, false);
    for (let win of state.windows) {
        let local = state.outputs[win.output];
        win.visible = !!local && win.workspaceId === local.activeWorkspaceId;
        if (win.visible) local.busy = true;
    }
    return state;
}

function outputFor(state, output) {
    return state.outputs[output] || { activeIndex: -1, occupied: {}, maxIndex: -1 };
}
