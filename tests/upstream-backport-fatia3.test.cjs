const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

const root = path.join(__dirname, "..");
const read = name => fs.readFileSync(path.join(root, name), "utf8");

test("live history trims past 150, oldest first", () => {
    const ctx = vm.createContext({});
    vm.runInContext(read("src/quickshell/notifications/NotificationState.js")
        .replace(/^\.pragma library\s*/, ""), ctx);
    const rows = Array.from({ length: 155 }, (_, i) => ({ uid: 155 - i }));
    assert.equal(JSON.stringify(ctx.trimUids(rows, 150)), JSON.stringify([1, 2, 3, 4, 5]));
    assert.equal(JSON.stringify(ctx.trimUids(rows.slice(0, 150), 150)), "[]");
    assert.equal(JSON.stringify(ctx.trimUids([], 150)), "[]");
});

test("manager caps live history and cleans dropped persisted images", () => {
    const source = read("src/quickshell/notifications/NotificationManager.qml");
    assert.match(source, /maxLiveHistory: 150/);
    assert.match(source, /root\.trimHistory\(\);/);
    assert.match(source, /_deleteCachedImage\(dropped\.image\)/);
    // Persisted entries never carry the live notification object.
    const entry = source.match(/function addToHistory\(notifData\) \{[\s\S]*?let newList/);
    assert.ok(entry && !entry[0].includes("notif:"), "live object must not be persisted");
});
