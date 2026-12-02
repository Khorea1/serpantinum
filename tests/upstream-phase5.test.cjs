const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const root = path.join(__dirname, '../src/quickshell');
const read = name => fs.readFileSync(path.join(root, name), 'utf8');
const plain = value => JSON.parse(JSON.stringify(value));
const main = read('Main.qml');

// Execute the actual QML JavaScript methods against small stand-ins for Qt.
function method(source, name) {
    const start = source.indexOf('    function ' + name + '(');
    assert.notEqual(start, -1, name);
    const end = source.indexOf('\n    }', start);
    assert.notEqual(end, -1, name);
    return source.slice(start, end + 6);
}
function context(methods, props = {}) {
    const c = vm.createContext({ console: { warn() {} }, ...props });
    c.masterWindow = c;
    for (const name of methods) vm.runInContext(method(main, name), c);
    return c;
}
function timer() {
    return { running: false, stops: 0, starts: 0,
        stop() { this.running = false; this.stops++; },
        restart() { this.running = true; this.starts++; } };
}

test('loading is retryable, component and instance failures are terminal and not cached', () => {
    const comp = { status: 1, errorString: () => 'broken', createObject: () => null };
    const c = context(['ensureWidgetItem'], { widgetCache: {}, componentCache: {}, savedWidgetStates: {},
        Component: { Loading: 1, Ready: 2, Error: 3 }, Qt: { createComponent: () => comp }, preloaderContainer: {} });
    assert.deepEqual(plain(c.ensureWidgetItem('volume', { comp: 'file' })), { item: null, error: false });
    comp.status = 3;
    assert.equal(c.ensureWidgetItem('volume', { comp: 'file' }).error, true);
    assert.equal(c.componentCache.volume, undefined);
    comp.status = 2;
    assert.equal(c.ensureWidgetItem('volume', { comp: 'file' }).error, true);
    assert.equal(c.componentCache.volume, undefined);
    const item = {};
    comp.createObject = () => item;
    assert.equal(c.ensureWidgetItem('volume', { comp: 'file' }).item, item);
    assert.equal(c.ensureWidgetItem('volume', { comp: 'file' }).item, item);
});

test('retry timer is bounded and stale generations cannot cancel a newer open', () => {
    const c = context(['cancelSwitch', 'retrySwitch'], { switchGeneration: 8, switchRetry: timer(), evictCacheTimer: timer(),
        targetActive: 'volume', currentActive: 'hidden', performanceMode: true });
    c.retrySwitch('volume', 'inputs', 7, 0);
    assert.equal(c.switchRetry.starts, 0);
    c.retrySwitch('volume', 'inputs', 8, 0);
    assert.equal(c.switchRetry.attempt, 1);
    assert.equal(c.switchRetry.arg, 'inputs');
    c.cancelSwitch(7, 'old error');
    assert.equal(c.targetActive, 'volume');
    c.retrySwitch('volume', 'apps', 8, 100);
    assert.equal(c.switchRetry.running, false);
    assert.equal(c.targetActive, 'hidden');
    assert.equal(c.evictCacheTimer.starts, 1);
});

test('opening and closing invalidate outstanding retries and do not evict a visible panel', () => {
    const calls = [];
    const c = context(['switchWidget'], { switchGeneration: 0, switchRetry: timer(), evictCacheTimer: timer(), delayedClear: timer(),
        performanceMode: true, currentActive: 'hidden', isVisible: false, screen: null,
        resolveTargetScreen: () => ({ name: 'DP-1' }), executeSwitch: (...args) => calls.push(args) });
    c.switchWidget('volume', 'apps');
    assert.equal(c.screen.name, 'DP-1');
    assert.deepEqual(calls[0], ['volume', 'apps', 1, 0]);
    c.switchRetry.restart();
    c.currentActive = 'volume'; c.isVisible = true;
    c.switchWidget('hidden', '');
    assert.equal(c.switchGeneration, 2);
    assert.equal(c.switchRetry.running, false);
    assert.equal(c.currentActive, 'hidden');
    assert.equal(c.isVisible, false);
    assert.equal(c.evictCacheTimer.running, true);
});

test('only volume is evicted and restored, only when hidden and in performance mode', () => {
    let destroyed = 0, cleared = 0, restored;
    const volume = { saveIdleState: () => ({ tab: 'apps' }), destroy: () => destroyed++ };
    const guide = { destroy: () => assert.fail('guide must not be evicted') };
    const stack = { currentItem: volume, clear() { cleared++; this.currentItem = null; } };
    const c = context(['evictIdleWidgets', 'ensureWidgetItem'], { performanceMode: false, isVisible: false, currentActive: 'hidden', targetActive: 'hidden',
        widgetCache: { volume, guide }, savedWidgetStates: {}, widgetStack: stack, StackView: { Immediate: 0 },
        componentCache: {}, Component: { Ready: 2 }, preloaderContainer: {}, Qt: { createComponent: () => ({ status: 2,
            createObject: () => ({ restoreIdleState: state => { restored = state; } }) }) } });
    c.evictIdleWidgets(); assert.equal(destroyed, 0);
    c.performanceMode = true; c.targetActive = 'volume'; c.evictIdleWidgets(); assert.equal(destroyed, 0);
    c.targetActive = 'hidden'; c.isVisible = true; c.evictIdleWidgets(); assert.equal(destroyed, 0);
    c.isVisible = false; c.evictIdleWidgets();
    assert.equal(destroyed, 1); assert.equal(cleared, 1); assert.equal(c.widgetCache.volume, undefined);
    assert.equal(c.widgetCache.guide, guide);
    assert.equal(c.ensureWidgetItem('volume', { comp: 'file' }).error, false);
    assert.deepEqual(restored, { tab: 'apps' });
    assert.equal(c.savedWidgetStates.volume, undefined);
});

test('volume state restoration validates tab and suppresses switch sound', () => {
    const src = read('volume/VolumePopup.qml');
    const c = vm.createContext({ activeTab: 'inputs', restoringIdleState: false });
    for (const name of ['saveIdleState', 'restoreIdleState']) vm.runInContext(method(src, name), c);
    assert.deepEqual(plain(c.saveIdleState()), { tab: 'inputs' });
    c.restoreIdleState({ tab: 'invalid' }); assert.equal(c.activeTab, 'inputs');
    c.restoreIdleState({ tab: 'apps' }); assert.equal(c.activeTab, 'apps');
    assert.equal(c.restoringIdleState, false);
    assert.match(src, /!restoringIdleState && typeof Sounds/);
});

test('hotplug closes only selectors whose screen disappeared, including capture mode', () => {
    const c = vm.createContext({});
    vm.runInContext(read('singletons/widgetcontrols/OverlayRouting.js'), c);
    const a = { name: 'DP-1' }, b = { name: 'DP-2' };
    const ctrl = (screen, visible) => ({ screen, isVisible: visible, captureMode: true, hide() { this.isVisible = false; this.captureMode = false; } });
    const controllers = { launcher: ctrl(a, true), clipboard: ctrl(b, false), pickwindow: ctrl(b, true), emoji: ctrl(null, true) };
    c.closeDisconnected(controllers, [a]);
    assert.equal(controllers.launcher.isVisible, true);
    assert.equal(controllers.clipboard.captureMode, true);
    assert.equal(controllers.pickwindow.isVisible, false);
    assert.equal(controllers.pickwindow.captureMode, false);
    assert.equal(controllers.emoji.isVisible, false);
    assert.match(read('singletons/widgetcontrols/ShellRouter.qml'), /function closeDisconnected\(\)[\s\S]*Routing\.closeDisconnected/);
    assert.match(read('Shell.qml'), /onScreensChanged\(\) \{ ShellRouter\.closeDisconnected\(\) \}/);
});

test('performance mode does not preload and pending IPC args go to pending panel', () => {
    assert.match(main, /running: Config\.dataReady && !masterWindow\.performanceMode/);
    assert.match(main, /if \(switchRetry\.running && masterWindow\.currentActive !== effectivelyActive\) \{\s*if \(arg !== "" && arg !== switchRetry\.arg\) switchRetry\.arg = arg/);
    assert.match(main, /interval: 50\s*repeat: false\s*property string widget:/);
});
