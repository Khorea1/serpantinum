// Shared note model; stale edits must not overwrite another monitor's save.
function parse(raw) {
    const notes = JSON.parse(raw);
    if (!Array.isArray(notes)) throw new Error("invalid notes");
    const ids = new Set();
    for (const note of notes) {
        if (!note || typeof note.id !== "string" || !note.id || ids.has(note.id) ||
            typeof note.title !== "string" || typeof note.content !== "string" ||
            typeof note.pinned !== "boolean" || !Number.isFinite(note.updatedAt)) throw new Error("invalid note");
        ids.add(note.id);
    }
    return notes;
}

function sorted(notes, query) {
    const q = String(query || "").toLowerCase();
    return notes.filter(n => (n.title + "\n" + n.content).toLowerCase().includes(q))
        .sort((a, b) => Number(b.pinned) - Number(a.pinned) || b.updatedAt - a.updatedAt);
}

function change(notes, original, replacement) {
    if ((!original && !replacement) || (original && replacement && original.id !== replacement.id))
        throw new Error("conflict");
    const id = replacement ? replacement.id : original.id;
    const index = notes.findIndex(n => n.id === id);
    if (original === null ? index !== -1 : index === -1 || JSON.stringify(notes[index]) !== JSON.stringify(original))
        throw new Error("conflict");
    const next = notes.slice();
    if (replacement) {
        parse(JSON.stringify([replacement]));
        if (index === -1) next.push(replacement);
        else next[index] = replacement;
    } else next.splice(index, 1);
    return next;
}

function preview(text) {
    const escaped = String(text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
    return escaped.split("\n").map(line => {
        const heading = /^(#{1,3}) (.*)$/.exec(line);
        if (heading) return "<b>" + heading[2] + "</b>";
        return line.replace(/^[-*] /, "• ").replace(/\*\*([^*]+)\*\*/g, "<b>$1</b>")
            .replace(/`([^`]+)`/g, "<tt>$1</tt>");
    }).join("<br>");
}
