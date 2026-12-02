// Legacy command and target aliases, in the original Main.qml priority order.
function overlayId(cmd, target) {
    let groups = [["launcher"], ["clipboard", "clip"], ["pickwindow", "windows"], ["emoji", "emojis"]];
    for (let aliases of groups) {
        if (aliases.indexOf(cmd) !== -1 || aliases.indexOf(target) !== -1) return aliases[0];
    }
    return "";
}

function dispatch(controllers, id, verb, screen, arg, capture) {
    let controller = controllers[id];
    if (!controller) return false;
    if (verb === "close") {
        controller.hide();
        return true;
    }
    if (!screen) return false;
    for (let key of Object.keys(controllers)) {
        if (key !== id) controllers[key].hide();
    }
    if (verb === "open") {
        if (id === "pickwindow") controller.show(screen, capture === true);
        else if (id === "emoji") controller.show(screen, arg);
        else controller.show(screen);
    } else {
        if (id === "emoji") controller.toggle(screen, arg);
        else controller.toggle(screen);
    }
    return true;
}

// Do not silently retarget an open selector (especially screenshot capture)
// when its output disappears. The next explicit open resolves a fresh output.
function closeDisconnected(controllers, screens) {
    for (let id of Object.keys(controllers)) {
        let controller = controllers[id];
        if (!controller.isVisible) continue;
        if (screens.indexOf(controller.screen) === -1) controller.hide();
    }
}
