// Work with both JavaScript arrays and Qt list models.
function screenList(screens) {
    if (!screens) return [];
    let count = typeof screens.length === "number" ? screens.length : screens.count;
    let result = [];
    for (let i = 0; i < count; i++) {
        let screen = screens[i] || (typeof screens.get === "function" ? screens.get(i) : null);
        if (screen) result.push(screen);
    }
    return result;
}

function matchScreen(screens, candidate) {
    if (candidate === undefined || candidate === null || candidate === "") return null;
    if (typeof candidate === "number") {
        return Number.isInteger(candidate) && candidate >= 0 ? screens[candidate] || null : null;
    }
    if (typeof candidate === "object" && screens.indexOf(candidate) !== -1) return candidate;
    let name = typeof candidate === "string" ? candidate : candidate.name;
    if (!name) return null;
    let matches = screens.filter(screen => screen.name === name);
    return matches.length === 1 ? matches[0] : null;
}

function focusedOutput(workspaces) {
    for (let ws of Object.values(workspaces || {})) {
        if (ws && ws.is_focused && ws.output) return ws.output;
    }
    return "";
}

function resolve(screens, preferred, candidates) {
    let list = screenList(screens);
    let exact = matchScreen(list, preferred);
    if (exact) return exact;
    for (let candidate of candidates || []) {
        let match = matchScreen(list, candidate);
        if (match) return match;
    }
    return list[0] || null;
}
