.pragma library

function normalizeKey(value) {
    return String(value || "").trim().toLowerCase();
}

function canonicalId(value) {
    return normalizeKey(value).replace(/(?:\.desktop)+$/, "");
}

function buildIndex(entries) {
    let byId = Object.create(null);
    let keys = Object.create(null);
    let wrappers = ["env", "sh", "bash", "zsh", "fish", "flatpak", "snap", "gtk-launch", "xdg-open", "gio", "systemd-run", "uwsm", "uwsm-app", "nix", "nix-shell", "java", "python", "python3", "wine", "electron", "dex", "sudo", "pkexec"];
    function put(key, id, rank) {
        if (key && (!keys[key] || keys[key].rank < rank)) keys[key] = { id: id, rank: rank };
    }
    for (let entry of entries) {
        if (!entry || !entry.id) continue;
        let id = canonicalId(entry.id);
        byId[id] = entry;
        put(id, id, 5);
        put(normalizeKey(entry.startupClass), id, 4);
        let executable = entry.command && entry.command.length ? String(entry.command[0]).split("/").pop() : "";
        executable = normalizeKey(executable);
        if (wrappers.indexOf(executable) === -1) put(executable, id, 3);
        let tail = id.substring(id.lastIndexOf(".") + 1);
        if (tail !== id) put(tail, id, 2);
        put(normalizeKey(entry.name), id, 1);
    }
    return { entries: byId, keys: keys };
}

function resolve(index, appId) {
    let key = canonicalId(appId);
    let match = index.keys[key] || index.keys[key.substring(key.lastIndexOf(".") + 1)];
    return match ? match.id : key;
}
