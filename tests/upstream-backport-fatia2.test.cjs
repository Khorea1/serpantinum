const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const os = require("node:os");
const { spawnSync } = require("node:child_process");

const root = path.join(__dirname, "..");
const read = name => fs.readFileSync(path.join(root, name), "utf8");

function suspendFixture(lockBody) {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), "suspend-"));
    fs.mkdirSync(path.join(dir, "system"), { recursive: true });
    fs.mkdirSync(path.join(dir, "bin"), { recursive: true });
    fs.mkdirSync(path.join(dir, "run/lock"), { recursive: true });
    fs.copyFileSync(path.join(root, "src/scripts/system/suspend.sh"),
        path.join(dir, "system/suspend.sh"));
    fs.writeFileSync(path.join(dir, "lock.sh"), lockBody);
    fs.writeFileSync(path.join(dir, "bin/systemctl"),
        '#!/bin/sh\necho "$@" >> "$FIXTURE_LOG"\n');
    fs.chmodSync(path.join(dir, "bin/systemctl"), 0o755);
    return dir;
}

function runSuspend(dir) {
    return spawnSync("bash", [path.join(dir, "system/suspend.sh")], {
        encoding: "utf8",
        env: { ...process.env, PATH: path.join(dir, "bin") + ":" + process.env.PATH,
            QS_RUN_LOCK: path.join(dir, "run/lock"),
            FIXTURE_LOG: path.join(dir, "log") },
    });
}

test("suspend waits for the lock marker and refuses without it", () => {
    let dir = suspendFixture('#!/bin/sh\nsleep 0.3\ntouch "$QS_RUN_LOCK/locked"\n');
    try {
        const ok = runSuspend(dir);
        assert.equal(ok.status, 0, ok.stderr);
        assert.match(fs.readFileSync(path.join(dir, "log"), "utf8"), /suspend/);
    } finally { fs.rmSync(dir, { recursive: true, force: true }); }

    dir = suspendFixture("#!/bin/sh\nexit 0\n");
    try {
        const refused = runSuspend(dir);
        assert.equal(refused.status, 1);
        assert.match(refused.stderr, /refusing to suspend unlocked/);
        assert.ok(!fs.existsSync(path.join(dir, "log")), "systemctl suspend not called");
    } finally { fs.rmSync(dir, { recursive: true, force: true }); }
});

test("lock marker only after surfaces shown; relock and freeze cleanup", () => {
    const lock = read("src/quickshell/lock/Lock.qml");
    assert.match(lock, /onSecureChanged: root\.markLockedWhenShown\(\)/);
    assert.match(lock, /shownSurfaces >= root\.connectedScreenCount/);
    assert.match(lock, /onFrameSwapped/);
    assert.doesNotMatch(lock, /if \(locked\) \{\s*Quickshell\.execDetached\(\["touch"/);
    assert.match(lock, /relockPending/);
    assert.match(lock, /timeout 3 grim/);
    assert.match(lock, /removeFreezeFiles\("\*"\)/);
    assert.match(lock, /"rm -f \\"\$1\\"\/lock_freeze_\*_\$2\.png"/);
});

test("early Enter is queued for PAM; auto-repeat does not fill password", () => {
    const lock = read("src/quickshell/lock/Lock.qml");
    assert.match(lock, /pendingPassword/);
    assert.match(lock, /onResponseRequiredChanged/);
    assert.match(lock, /root\.submitPassword\(passwordInput\.text\)/);
    assert.match(lock, /root\.submitPassword\(finalText\)/);
    assert.doesNotMatch(lock, /pam\.respond\(passwordInput\.text\)/);
    for (const name of ["src/quickshell/lock/Lock.qml",
        "src/quickshell/reusables/inputs/PasswordInput.qml"]) {
        assert.match(read(name),
            /event\.isAutoRepeat && event\.key !== Qt\.Key_Backspace/, name);
    }
});

test("poweroff/reboot share fallback and never unlink the daemon lock", () => {
    for (const action of ["poweroff", "reboot"]) {
        assert.match(read(`src/scripts/system/${action}.sh`),
            new RegExp(`power\.sh" ${action}`));
    }
    const power = read("src/scripts/system/power.sh");
    assert.doesNotMatch(power, /serpantinumd\.lock/);
    assert.match(power, /serpantinumd\.pid/);
    const bad = spawnSync("bash", [path.join(root, "src/scripts/system/power.sh"), "bogus"],
        { encoding: "utf8" });
    assert.equal(bad.status, 2);
});

test("brightness slider hides when no display can be controlled", () => {
    const panel = read("src/quickshell/syspanel/SystemPanel.qml");
    assert.match(panel, /brightnessAvailable = backend !== "none"/);
    assert.match(panel, /visible: root\.brightnessAvailable/);
});
