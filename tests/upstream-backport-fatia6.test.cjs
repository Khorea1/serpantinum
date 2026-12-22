const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const os = require("node:os");
const { spawn, spawnSync } = require("node:child_process");

const root = path.join(__dirname, "..");
const read = name => fs.readFileSync(path.join(root, name), "utf8");
const sleep = ms => new Promise(resolve => setTimeout(resolve, ms));
const waitFor = async (fn, timeout = 6000) => {
    const start = Date.now();
    while (!fn() && Date.now() - start < timeout) await sleep(100);
    return fn();
};

test("daemon lock file is never unlinked", () => {
    for (const name of ["bin/serpantinumd", "bin/serpantinum",
        "src/scripts/system/exit.sh", "src/scripts/system/poweroff.sh",
        "src/scripts/system/reboot.sh"]) {
        assert.doesNotMatch(read(name), /rm -f[^\n]*serpantinumd\.lock/, name);
    }
    assert.match(read("bin/serpantinumd"), /DAEMON_RUN_DIR="\$\{XDG_RUNTIME_DIR:-\/tmp\}"/);
    assert.match(read("src/scripts/system/exit.sh"), /systemd-run --user --scope/);
    assert.match(read("bin/serpantinumd"), /--log-rules/);
});

test("daemon lifecycle: runtime lock, single instance, restart after stop", async (t) => {
    if (fs.existsSync("/tmp/serpantinumd.pid")) {
        t.skip("a real daemon pid file exists; not interfering");
        return;
    }
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), "serpantinumd-test-"));
    const runDir = path.join(dir, "run");
    const binDir = path.join(dir, "bin");
    fs.mkdirSync(runDir); fs.mkdirSync(binDir);
    fs.writeFileSync(path.join(binDir, "quickshell"), "#!/bin/sh\nsleep 30\n", { mode: 0o755 });
    const env = { ...process.env, XDG_RUNTIME_DIR: runDir,
        PATH: binDir + ":" + process.env.PATH,
        SERPANTINUM_DIR: path.join(root, "src"),
        MAIN_QML: path.join(root, "src/quickshell/Shell.qml") };
    const daemon = path.join(root, "bin/serpantinumd");
    let child = null;
    try {
        child = spawn("bash", [daemon, "start"], { env, stdio: "ignore" });
        assert.ok(await waitFor(() => fs.existsSync(path.join(runDir, "serpantinumd.pid"))),
            "pid in runtime dir");
        assert.ok(fs.existsSync(path.join(runDir, "serpantinumd.lock")), "lock in runtime dir");
        assert.equal(spawnSync("bash", [daemon, "status"], { env, encoding: "utf8" }).status, 0);
        assert.equal(spawnSync("bash", [daemon, "start"], { env, encoding: "utf8" }).status, 1,
            "second start must refuse");
        assert.equal(spawnSync("bash", [daemon, "stop"], { env, encoding: "utf8" }).status, 0);
        await sleep(600);
        assert.ok(fs.existsSync(path.join(runDir, "serpantinumd.lock")),
            "lock file survives stop (never unlink a held flock)");
        assert.ok(!fs.existsSync(path.join(runDir, "serpantinumd.pid")), "pid removed on stop");
        assert.equal(spawnSync("bash", [daemon, "status"], { env, encoding: "utf8" }).status, 1);
        child = spawn("bash", [daemon, "start"], { env, stdio: "ignore" });
        assert.ok(await waitFor(() =>
            spawnSync("bash", [daemon, "status"], { env, encoding: "utf8" }).status === 0),
            "restarted daemon reports running");
        assert.equal(spawnSync("bash", [daemon, "status"], { env, encoding: "utf8" }).status, 0,
            "restart after stop works with the surviving lock file");
        spawnSync("bash", [daemon, "stop"], { env, encoding: "utf8" });
        await sleep(600);
    } finally {
        if (child) child.kill("SIGKILL");
        fs.rmSync("/tmp/serpantinumd.pid", { force: true });
        fs.rmSync("/tmp/serpantinumd.lock", { force: true });
        fs.rmSync(dir, { recursive: true, force: true });
    }
});
