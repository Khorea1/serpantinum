// Keep identity checks independent of QML so hotplug/replacement can be tested.
function replaceWindow(windows, kind, screenName, window) {
    if (!kind || !screenName || !window) return windows;
    const bucket = windows[kind] || Object.create(null);
    if (bucket[screenName] === window) return windows;
    const next = Object.assign(Object.create(null), windows);
    const nextBucket = Object.assign(Object.create(null), bucket);
    // A window moving to another output must not leave its previous key alive.
    for (const key of Object.keys(nextBucket)) {
        if (nextBucket[key] === window) delete nextBucket[key];
    }
    nextBucket[screenName] = window;
    next[kind] = nextBucket;
    return next;
}

function removeWindow(windows, kind, screenName, window) {
    const bucket = windows[kind];
    if (!bucket || !screenName || !window || bucket[screenName] !== window) return windows;
    const next = Object.assign(Object.create(null), windows);
    const nextBucket = Object.assign(Object.create(null), bucket);
    delete nextBucket[screenName];
    if (Object.keys(nextBucket).length) next[kind] = nextBucket;
    else delete next[kind];
    return next;
}

function windowOf(windows, kind, screenName) {
    const bucket = windows[kind];
    if (!bucket || !screenName) return null;
    return bucket[screenName] || null;
}

function barHidden(bar, fallback) {
    // Preserve the legacy compositor fallback; the live bar also knows about
    // redactor visibility and fullscreen on Niri/Sway.
    return Boolean(fallback || (bar && (bar.shouldHideForRedact || bar.isFullscreenActive)));
}

function dockLength(dock, fallback) {
    // Quickactions reserves a padded span even when the dock is autohidden.
    // Never shrink it based on an animation or an incomplete dock model.
    if (!dock || !dock.initialized || !dock.dockEnabled) return fallback;
    const live = Number(dock.dockTotalLength);
    return Number.isFinite(live) && live > 0 ? Math.max(fallback, live) : fallback;
}

function barStyle(config) {
    const style = config && config.style;
    if (typeof style === "string") return style;
    if (style && typeof style === "object") {
        if (style.fill || style.mode === "fill") return "fill";
        if (style.solid || style.mode === "solid") return "solid";
    }
    return "modular";
}

// Same positioning rules for both tray and side-music popouts. centerOffset
// retains the music popup's original vertical offset.
function popupAxis(extent, size, target, perpendicular, alignFar, solid, barHeight, margin, edgeBound, centerOffset) {
    let pos;
    if (!perpendicular) {
        pos = target - size / 2 + centerOffset;
    } else if (alignFar) {
        const barEdge = target > extent / 2 ? target : extent - barHeight;
        pos = solid ? extent - barHeight - size : barEdge - size - margin;
    } else {
        const barEdge = target > 0 && target < extent / 2 ? target : barHeight;
        pos = solid ? barHeight : barEdge + margin;
    }
    return Math.max(edgeBound, Math.min(extent - size - edgeBound, pos));
}
