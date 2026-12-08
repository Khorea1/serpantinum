// Serialize requests, keeping only the newest pending operation per output.
// Never cancel a running external command: its completion is ordered before
// the next operation, so an old image cannot win after a newer one.
function enqueue(queue, request) {
    return queue.filter(entry => entry.output !== request.output).concat([request]);
}

function targetNames(screens, requested) {
    let names = [];
    for (let i = 0; i < screens.length; i++) {
        if (screens[i] && screens[i].name) names.push(screens[i].name);
    }
    if (!requested || requested === "all") return names;
    return names.indexOf(requested) !== -1 ? [requested] : [];
}
