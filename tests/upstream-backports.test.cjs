const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const vm = require('node:vm');
const { spawnSync } = require('node:child_process');

const root = path.join(__dirname, '../src/quickshell');
const read = name => fs.readFileSync(path.join(root, name), 'utf8');

test('12-hour clock converts midnight, noon and afternoon hours', () => {
    const source = read('singletons/system/DateTime.qml');
    const match = source.match(/if \(amPmFormat !== "" && hourFormat\.charAt\(0\) === "h"\) \{\n[\s\S]*?\n\s*\}/);
    assert.ok(match, '12-hour conversion block not found');
    for (const [hour, format, expected] of [[0, 'h', '12'], [12, 'h', '12'], [13, 'h', '1'], [23, 'h', '11'], [13, 'hh', '01']]) {
        const context = vm.createContext({ d: { getHours: () => hour }, hourFormat: format, amPmFormat: 'AP', curHour: String(hour) });
        vm.runInContext(match[0], context);
        assert.equal(context.curHour, expected);
    }
});


test('font cache detects missing files and empty cache', () => {
    const source = read('singletons/theme/ThemeBackend.qml');
    const begin = source.indexOf('let cmd = "CACHE=');
    const forceCheck = source.indexOf('$3', begin);
    const finish = source.lastIndexOf('cmd +=', forceCheck);
    const staleBlock = source.slice(begin, source.lastIndexOf('\n', finish));
    assert.ok(begin >= 0 && finish > begin && staleBlock.includes('STALE=true'), 'font cache stale detection not found');
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'font-cache-test-'));
    try {
        const sys = path.join(dir, 'system');
        fs.mkdirSync(sys);
        const font = path.join(sys, 'font.ttf');
        const other = path.join(dir, 'other.ttf');
        const cacheFile = path.join(dir, 'cache');
        fs.writeFileSync(font, '');
        fs.writeFileSync(other, '');
        const cmd = vm.runInNewContext(staleBlock + '\ncmd');
        const stale = contents => {
            fs.writeFileSync(cacheFile, contents);
            const result = spawnSync('bash', ['-c', cmd + 'printf "%s\\n" "$STALE"', '_', cacheFile, sys, 'false'], { encoding: 'utf8' });
            assert.ifError(result.error);
            assert.equal(result.status, 0, result.stderr);
            return result.stdout.trim();
        };
        assert.equal(stale('Bundled|' + font + '\nMissing|' + dir + '/removed.ttf\n'), 'true');
        assert.equal(stale('Bundled|' + font + '\nOther|' + other + '\n'), 'false');
        assert.equal(stale(''), 'true');
    } finally {
        fs.rmSync(dir, { recursive: true, force: true });
    }
});

test('audio cache preserves identities and isolates output, input, and app lists', () => {
    const context = vm.createContext({});
    vm.runInContext(read('singletons/audio/AudioCache.js').replace(/^\.pragma library\s*/, ''), context);
    const a = {}, b = {};
    const initial = [a, b];
    assert.equal(context.updateOutputs(initial), initial);
    assert.equal(context.updateOutputs([a, b]), initial);
    const changed = [b, a];
    assert.equal(context.updateOutputs(changed), changed);
    const input = [a];
    const apps = [b];
    assert.equal(context.updateInputs(input), input);
    assert.equal(context.updateApps(apps), apps);
    assert.equal(context.updateOutputs([b, a]), changed);
    assert.equal(context.updateInputs([a]), input);
    assert.equal(context.updateApps([b]), apps);
    const emptied = [];
    assert.equal(context.updateOutputs(emptied), emptied);
    assert.equal(context.updateOutputs([]), emptied);
});

// Exercise the actual watcher command with a payload larger than a pipe buffer.
// No compositor, wl-paste process, or live clipboard is required.
test('clipboard watcher drains binary input before emitting one notification', () => {
    const source = read('clipboard/Clipboard.qml');
    const match = source.match(/id: clipWatcher\s+running: true\s+command: (\[[^\n]+\])/);
    assert.ok(match, 'watcher command not found');
    const argv = JSON.parse(match[1]);
    assert.deepEqual(argv.slice(0, 4), ['wl-paste', '--watch', 'sh', '-c']);
    const data = Buffer.alloc(4 * 1024 * 1024, 0x61);
    const result = spawnSync(argv[2], argv.slice(3), { input: data, timeout: 8000 });
    assert.ifError(result.error);
    assert.equal(result.status, 0, result.stderr.toString());
    assert.equal(result.stdout.toString(), '1\n');
});

// Run the actual QML JavaScript with a small stand-in for its property bindings.
// This tests retry policy only; a Quickshell runtime test is still required.
test('Cava retry budget survives delays and resets when demand ends', () => {
    const source = read('singletons/audio/Cava.qml');
    const retry = source.match(/    function restartCava\(\) \{\n([\s\S]*?)\n    \}/);
    const demand = source.match(/    onHasDemandChanged: \{\n([\s\S]*?)\n    \}/);
    const enabled = source.match(/property bool processEnabled: ([^\n]+)/);
    assert.ok(retry && demand && enabled);
    let pending = false;
    const context = vm.createContext({
        hasDemand: true, demandPrepared: true, nativeRequested: false, nativeAttempt: false, nativeFailed: false, isRestarting: false, consecutiveCrashes: 0,
        restartTimer: { restart() { pending = true; }, stop() { pending = false; } }
    });
    context.root = context;
    Object.defineProperty(context, 'processEnabled', { get: () => vm.runInContext(enabled[1], context) });
    vm.runInContext(`function restartCava() {${retry[1]}}`, context);
    for (let count = 1; count <= 5; count++) {
        context.restartCava();
        assert.equal(context.consecutiveCrashes, count);
        assert.equal(context.processEnabled, false);
        assert.equal(pending, count < 5);
        // Simulate the restart timer firing, or no timer on the last failure.
        if (pending) { pending = false; context.isRestarting = false; }
        assert.equal(context.processEnabled, count < 5);
    }
    context.restartCava();
    assert.equal(context.consecutiveCrashes, 5);
    context.hasDemand = false;
    vm.runInContext(demand[1], context);
    assert.equal(context.consecutiveCrashes, 0);
    assert.equal(context.processEnabled, false);
    context.hasDemand = true;
    vm.runInContext(demand[1], context);
    assert.equal(context.processEnabled, true);
});
