const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const os = require("node:os");
const vm = require("node:vm");
const { spawnSync } = require("node:child_process");

const root = path.join(__dirname, "..");
const read = name => fs.readFileSync(path.join(root, name), "utf8");

test("formatGb scales disk sizes past 1 TB", () => {
    const ctx = vm.createContext({});
    vm.runInContext(read("src/quickshell/singletons/info/SysDataModel.js").replace(/^\.pragma library\s*/, ""), ctx);
    assert.equal(ctx.formatGb(512), "512.0G");
    assert.equal(ctx.formatGb(1023.9), "1023.9G");
    assert.equal(ctx.formatGb(1024), "1.0T");
    assert.equal(ctx.formatGb(2048), "2.0T");
    assert.equal(ctx.formatGb(1024 * 1024), "1.0P");
});

test("screenshot unique_path never overwrites an existing capture", () => {
    const source = read("src/scripts/screenshot.sh");
    const match = source.match(/unique_path\(\) \{[\s\S]*?\n\}/);
    assert.ok(match, "unique_path not found");
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), "unique-path-"));
    try {
        const first = path.join(dir, "Screenshot_2026-12-22.png");
        assert.equal(spawnSync("bash", ["-c", match[0] + "\nunique_path \"$1\"", "_", first], { encoding: "utf8" }).stdout, first);
        fs.writeFileSync(first, "a");
        fs.writeFileSync(path.join(dir, "Screenshot_2026-12-22-1.png"), "b");
        const got = spawnSync("bash", ["-c", match[0] + "\nunique_path \"$1\"", "_", first], { encoding: "utf8" }).stdout;
        assert.equal(got, path.join(dir, "Screenshot_2026-12-22-2.png"));
        assert.ok(source.includes("FILENAME=" + String.fromCharCode(34,36,40) + "unique_path "));
        assert.ok(source.includes("VID_FILENAME=" + String.fromCharCode(34,36,40) + "unique_path "));
    } finally {
        fs.rmSync(dir, { recursive: true, force: true });
    }
});

test("screenshot toasts do not leave a sender waiting for a click", () => {
    const source = read("src/scripts/screenshot.sh");
    assert.doesNotMatch(source, /ACTION=$\(notify-send/);
    const toasts = source.match(/timeout 20 notify-send [^\n]*open-folder:/g) || [];
    assert.equal(toasts.length, 2);
});

test("invokeAction opens open-folder dirs as argv and rejects relative paths", () => {
    const source = read("src/quickshell/notifications/NotificationManager.qml");
    const match = source.match(/function invokeAction\(n, identifier\) \{[\s\S]*?\n    \}/);
    assert.ok(match, "invokeAction not found");
    const opened = [];
    const ctx = vm.createContext({ Quickshell: { execDetached: argv => opened.push(argv) } });
    vm.runInContext(match[0], ctx);
    let invoked = 0;
    const n = { actions: [{ identifier: "open-folder:%2Fhome%2Fuser%2FImagens%20x", invoke: () => invoked++ }] };
    ctx.invokeAction(n, "open-folder:%2Fhome%2Fuser%2FImagens%20x");
    assert.equal(invoked, 1);
    assert.equal(JSON.stringify(opened), JSON.stringify([["xdg-open", "/home/user/Imagens x"]]));
    ctx.invokeAction(null, "open-folder:relative%2Fpath");
    ctx.invokeAction(null, "open-folder:%2Ftmp%0Aevil");
    assert.equal(opened.length, 1);
});

test("wallpaper scripts report unexpected failures instead of swallowing them", () => {
    for (const name of ["get_ddg_links.py", "get_wallhaven_links.py", "search_worker.py"]) {
        assert.match(read("src/scripts/wallpaper/" + name), /traceback\.print_exc\(\)/, name);
    }
    assert.doesNotMatch(read("src/scripts/wallpaper/download_wallpaper.py"), /except Exception:/);
});

test("runtime values reach shell commands as argv, not spliced scripts", () => {
    const files = [
        "src/quickshell/guide/display/DisplayWidgetsTab.qml",
        "src/quickshell/guide/notifications/NotificationsTab.qml",
        "src/quickshell/guide/theme/ThemeTab.qml",
        "src/quickshell/network/NetworkPopup.qml",
        "src/quickshell/singletons/environment/Weather.qml",
        "src/quickshell/singletons/environment/Location.qml",
        "src/quickshell/clipboard/Clipboard.qml",
        "src/quickshell/screenshot/ScreenshotOverlay.qml"
    ];
    for (const name of files) {
        assert.doesNotMatch(read(name), /escapeBash|shEsc|locEscaped/, name);
    }
    assert.match(read("src/quickshell/network/NetworkPopup.qml"), /COPY:/);
    assert.match(read("src/quickshell/singletons/theme/ThemeBackend.qml"), /CACHE=\$1/);
});
