.pragma library

function groupKey(row) {
    const base = row.groupKey || row.appName || "System";
    return row.urgency === 2 ? base + "_crit_" + row.uid : base;
}

function groups(rows) {
    const byKey = new Map();
    for (const row of rows) {
        const key = groupKey(row);
        if (!byKey.has(key)) {
            byKey.set(key, { groupKey: key, displayName: row.displayName || row.appName || "System",
                icon: row.iconPath || "", count: 0, unreadCount: 0,
                latestSummary: row.summary || "", latestBody: row.body || "",
                latestTimestamp: row.timestamp || 0, items: [] });
        }
        const group = byKey.get(key);
        // Never serialize the live QML notification object into the model.
        const member = {};
        for (const field of ["uid", "historyId", "appName", "summary", "body", "htmlBody", "iconPath", "image", "imagePath", "actionsJson", "hasActions", "timestamp", "urgency", "read"])
            member[field] = row[field];
        group.items.push(member);
        group.count++;
        if (!row.read) group.unreadCount++;
        if ((row.timestamp || 0) > group.latestTimestamp) {
            group.latestTimestamp = row.timestamp;
            group.latestSummary = row.summary || "";
            group.latestBody = row.body || "";
        }
    }
    return Array.from(byKey.values());
}

// Rows are newest-first; returns uids past the cap, oldest first.
function trimUids(rows, maxCount) {
    if (!Array.isArray(rows) || rows.length <= maxCount) return [];
    return rows.slice(maxCount).map(row => row.uid).reverse();
}

function matchingLiveUid(entry, rows) {
    if (!entry || !entry.id) return null;
    const row = rows.find(row => row.historyId === entry.id && row.uid === entry.uid);
    return row ? row.uid : null;
}
