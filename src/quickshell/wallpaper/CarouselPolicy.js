// Intervals are in seconds in settings, milliseconds in the scheduler.
function interval(value) {
    if (typeof value !== "number" || !Number.isFinite(value)) return 1800;
    return Math.max(10, Math.min(604800, Math.round(value)));
}

function sync(states, names, current, now, delay) {
    let next = Object.create(null);
    for (let name of names) {
        next[name] = Object.prototype.hasOwnProperty.call(states, name) ? states[name] :
            { due: now + delay, seen: Object.prototype.hasOwnProperty.call(current, name) && current[name] ? [current[name]] : [] };
    }
    return next;
}

function record(states, name, path, now, delay) {
    if (!states[name]) return states;
    let next = Object.assign(Object.create(null), states);
    let seen = states[name].seen;
    next[name] = { due: now + delay, seen: path ? seen.filter(p => p !== path).concat([path]) : [] };
    return next;
}

function defer(states, name, now, delay) {
    if (!states[name]) return states;
    let next = Object.assign(Object.create(null), states);
    next[name] = { due: now + delay, seen: states[name].seen };
    return next;
}

function nextDelay(states, now) {
    let deadlines = Object.keys(states).map(name => states[name].due - now);
    return deadlines.length ? Math.max(250, Math.min(60000, Math.min(...deadlines))) : 60000;
}

function pick(files, seen, current, random) {
    let unique = Array.from(new Set(files));
    // Keep a bounded history, dropping files that disappeared from the directory.
    let history = seen.filter(p => unique.indexOf(p) !== -1);
    let alternatives = unique.filter(p => p !== current);
    if (!alternatives.length) return { path: "", seen: history };
    let pool = alternatives.filter(p => history.indexOf(p) === -1);
    if (!pool.length) {
        history = current && unique.indexOf(current) !== -1 ? [current] : [];
        pool = alternatives;
    }
    let path = pool[Math.min(pool.length - 1, Math.max(0, Math.floor(random * pool.length)))];
    // A failed application must not count as shown: record only on wallpaperApplied.
    return { path: path, seen: history };
}

function eligible(snapshot, names, revision, busy) {
    return snapshot.filter(entry => names.indexOf(entry.output) !== -1 &&
        revision(entry.output) === entry.revision && !busy(entry.output));
}
