const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const source = fs.readFileSync(path.join(__dirname, '../src/quickshell/singletons/audio/Cava.qml'), 'utf8');
function body(name) {
    const match = source.match(new RegExp(`    ${name} \\{\\n([\\s\\S]*?)\\n    \\}`));
    assert.ok(match, name);
    return match[1];
}
function context() {
    const c = vm.createContext({barCount: 4, hasDemand: false, demandPrepared: false,
        nativeRequested: true, nativeAttempt: false, nativeFailed: false,
        isRestarting: false, consecutiveCrashes: 0, timer: false});
    c.root = c;
    c.restartTimer = { restart: () => { c.timer = true; }, stop: () => { c.timer = false; } };
    const expr = key => source.match(new RegExp(`property bool ${key}: ([^\\n]+)`))[1];
    for (const key of ['usingNative','processEnabled']) Object.defineProperty(c, key, { get: () => vm.runInContext(expr(key), c) });
    for (const name of ['restartCava()', 'handleSpectrumExit()', 'parseNativeFrame(line)']) {
        vm.runInContext(`function ${name} {${body('function ' + name.replace(/[()]/g, '\\$&'))}}`, c);
    }
    c.demand = enabled => { c.hasDemand = enabled; vm.runInContext(body('onHasDemandChanged:'), c); };
    return c;
}
test('native frames require exact length and finite normalized numeric values', () => {
    const c = context();
    assert.deepEqual(Array.from(c.parseNativeFrame('[0,0.4,1,0]')), [0,0.4,1,0]);
    for (const bad of ['[]','[0,0,0,2]','[0,0,0,-1]','[0,0,0,"1"]','[0,0,0,1e999]','garbage','null']) {
        assert.equal(c.parseNativeFrame(bad), null);
    }
});
test('native failure falls back once per demand and preserves Cava retry budget', () => {
    const c = context();
    assert.equal(c.processEnabled, false);
    c.demand(true);
    assert.equal(c.usingNative, true);
    assert.equal(c.processEnabled, true);
    c.handleSpectrumExit();
    assert.equal(c.usingNative, false);
    assert.equal(c.processEnabled, false);
    assert.equal(c.timer, true);
    assert.equal(c.consecutiveCrashes, 0);
    c.isRestarting = false;
    c.handleSpectrumExit();
    assert.equal(c.consecutiveCrashes, 1);
    c.demand(false);
    assert.equal(c.processEnabled, false);
    c.demand(true);
    assert.equal(c.usingNative, true);
    assert.equal(c.consecutiveCrashes, 0);
});
test('backend selection is stable until next demand', () => {
    const c = context();
    c.nativeRequested = false;
    c.demand(true);
    assert.equal(c.usingNative, false);
    c.nativeRequested = true;
    assert.equal(c.usingNative, false);
    c.demand(false);
    c.demand(true);
    assert.equal(c.usingNative, true);
    assert.match(source, /running: cavaProcess.running && root.isPlaying && !root.usingNative/);
});
