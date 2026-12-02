.pragma library

function initialState() {
    return { initialized: false, notifiedFull: false, notifiedLow: false,
        notifiedCritical: false, lastNotifTime: 0, lastNotifType: "" };
}

function restore(text) {
    let state = initialState();
    try {
        let data = JSON.parse(text);
        if (!data || typeof data !== "object" || Array.isArray(data)) return state;
        for (let key of ["initialized", "notifiedFull", "notifiedLow", "notifiedCritical"]) {
            if (typeof data[key] === "boolean") state[key] = data[key];
        }
        if (Number.isFinite(data.lastNotifTime) && data.lastNotifTime >= 0)
            state.lastNotifTime = data.lastNotifTime;
        if (["full", "low", "critical"].includes(data.lastNotifType))
            state.lastNotifType = data.lastNotifType;
    } catch (e) {}
    return state;
}

// Evaluate transitions without consuming an event until the caller dispatches it.
function evaluate(previous, pct, charging, fullyCharged, now) {
    let state = Object.assign({}, previous);
    let full = pct >= 100 || fullyCharged;
    if (!state.initialized) {
        state.initialized = true;
        // A shell reload at full charge is not a new charging event.
        if (charging && full) state.notifiedFull = true;
    }
    if (pct < 95 && !fullyCharged) state.notifiedFull = false;
    if ((charging && pct > 20) || (!charging && pct > 25)) {
        state.notifiedLow = false;
        state.notifiedCritical = false;
    }

    let event = "";
    if (charging && full && !state.notifiedFull) event = "full";
    else if (!charging && pct <= 5 && !state.notifiedCritical) event = "critical";
    else if (!charging && pct > 5 && pct <= 20 && !state.notifiedLow) event = "low";

    let delay = 0;
    if (event && state.lastNotifTime > 0 && state.lastNotifTime <= now) {
        let elapsed = now - state.lastNotifTime;
        if (state.lastNotifType === event) delay = Math.max(0, 60000 - elapsed);
        // Escalation to critical must not be suppressed by a recent low alert.
        else if (event !== "critical") delay = Math.max(0, 3000 - elapsed);
    }
    return { state: state, event: event, delay: delay };
}

function acknowledge(previous, event, now) {
    let state = Object.assign({}, previous);
    if (event === "full") state.notifiedFull = true;
    else if (event === "low") state.notifiedLow = true;
    else if (event === "critical") {
        state.notifiedLow = true;
        state.notifiedCritical = true;
    } else return state;
    state.lastNotifType = event;
    state.lastNotifTime = now;
    return state;
}
