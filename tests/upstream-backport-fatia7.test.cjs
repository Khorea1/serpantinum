const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const os = require("node:os");
const { spawnSync } = require("node:child_process");

const root = path.join(__dirname, "..");
const read = name => fs.readFileSync(path.join(root, name), "utf8");

test("community preset allowlist keeps notification policy and machine settings out", () => {
    const allowlist = JSON.parse(read("src/assets/community/allowlist.json"));
    const deny = new Set(allowlist.settings.deny);
    for (const key of ["notifications.dnd", "notifications.rules", "notifications.sound",
        "notifications.soundFile", "notifications.timeoutLow", "notifications.timeoutNormal",
        "notifications.timeoutCritical", "notifications.overrideAppTimeouts",
        "notifications.rightClickClose", "dock.apps", "dock.editing",
        "bar.monitors", "bar.workspaces", "theme.apps"]) {
        assert.ok(deny.has(key), key + " must be denied");
    }
    const allow = allowlist.settings.allow;
    assert.ok(!allow.includes("notifications"), "whole notifications section must not be allowed");
});

test("preset bundle unpacking has a total size budget", () => {
    const source = read("src/quickshell/singletons/system/CommunityPresets.qml");
    assert.match(source, /budget = LIMIT/);
    assert.match(source, /budget -= len\(data\)/);
});

test("downloaded presets and widget editor target the focused monitor", () => {
    assert.match(read("src/quickshell/singletons/system/CommunityPresets.qml"),
        /let screen = ScreenResolver\.resolve\(\);/);
    assert.match(read("src/quickshell/widgets/WidgetRedactor.qml"),
        /let focused = ScreenResolver\.resolve\(\);/);
});

test("preset link handler quotes Exec arguments only when needed", () => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), "preset-url-"));
    try {
        const env = { ...process.env, HOME: dir, XDG_DATA_HOME: path.join(dir, "data"),
            SERPANTINUM_QUICKSHELL: "/usr/bin/quickshell" };
        const result = spawnSync("bash", [path.join(root, "src/scripts/preset_url.sh"), "--register"],
            { encoding: "utf8", env });
        assert.equal(result.status, 0, result.stderr);
        const entry = fs.readFileSync(path.join(dir, "data/applications/serpantinum-url.desktop"), "utf8");
        const exec = entry.split("\n").find(line => line.startsWith("Exec="));
        assert.ok(exec, "Exec line missing");
        assert.doesNotMatch(exec, /"/, "plain paths must not be quoted: " + exec);
        assert.match(exec, /SERPANTINUM_QUICKSHELL=\/usr\/bin\/quickshell/);
        assert.match(exec, /preset_url\.sh %u$/);
    } finally {
        fs.rmSync(dir, { recursive: true, force: true });
    }
});
