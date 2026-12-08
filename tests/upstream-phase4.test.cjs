const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const root = path.join(__dirname, '../src/quickshell');
const read = name => fs.readFileSync(path.join(root, name), 'utf8');
const load = name => {
    const context = vm.createContext({});
    vm.runInContext(read('singletons/widgetcontrols/' + name), context);
    return context;
};
const selection = load('ScreenSelection.js');
const routing = load('OverlayRouting.js');
const a = { name: 'DP-1' }, b = { name: 'HDMI-A-1' };

function mockControllers() {
    const calls = [];
    const controllers = Object.fromEntries(['launcher', 'clipboard', 'pickwindow', 'emoji'].map(id => [id, {
        hide: () => calls.push([id, 'hide']),
        show: (...args) => calls.push([id, 'show', ...args]),
        toggle: (...args) => calls.push([id, 'toggle', ...args])
    }]));
    return { controllers, calls };
}

test('screen resolution supports live objects, names, indices and Qt models', () => {
    const screens = [a, b];
    assert.equal(selection.resolve(screens, b, [a]), b);
    assert.equal(selection.resolve(screens, { name: b.name }, [a]), b);
    assert.equal(selection.resolve(screens, b.name, [a]), b);
    assert.equal(selection.resolve(screens, 1, [a]), b);
    assert.equal(selection.resolve({ count: 2, get: i => screens[i] }, 1, []), b);
});

test('screen resolution discards stale outputs and returns null without a screen', () => {
    const gone = { name: 'DP-9' };
    for (const preferred of [gone, gone.name, -1, 3, 0.5, NaN, null]) {
        assert.equal(selection.resolve([a, b], preferred, [gone, b]), b);
    }
    assert.equal(selection.resolve([], gone, [gone]), null);
    assert.equal(selection.matchScreen([a, { name: a.name }], a.name), null);
    assert.equal(selection.matchScreen([a, { name: a.name }], a), a);
});

test('Niri focused workspace wins even when it has no active window', () => {
    const workspaces = { 10: { output: a.name, is_active: true }, 20: { output: b.name, is_active: true, is_focused: true, active_window_id: null } };
    assert.equal(selection.focusedOutput(workspaces), b.name);
    assert.equal(selection.resolve([a, b], null, [selection.focusedOutput(workspaces), a]), b);
    assert.equal(selection.focusedOutput({ 10: { output: a.name, is_active: true } }), '');
    assert.equal(selection.focusedOutput(null), '');
});

test('legacy IPC aliases and precedence remain compatible', () => {
    for (const [alias, id] of [['launcher', 'launcher'], ['clip', 'clipboard'], ['clipboard', 'clipboard'], ['windows', 'pickwindow'], ['pickwindow', 'pickwindow'], ['emojis', 'emoji'], ['emoji', 'emoji']]) {
        assert.equal(routing.overlayId('open', alias), id);
        assert.equal(routing.overlayId(alias, ''), id);
    }
    assert.equal(routing.overlayId('emoji', 'launcher'), 'launcher');
    assert.equal(routing.overlayId('toggle', 'network'), '');
    assert.equal(routing.overlayId('toggle', 'quickactions'), '');
});

test('open/toggle hide only other selectors and forward mode and screen', () => {
    const { controllers, calls } = mockControllers();
    assert.equal(routing.dispatch(controllers, 'emoji', 'toggle', b, 'kao'), true);
    assert.deepEqual(calls, [['launcher', 'hide'], ['clipboard', 'hide'], ['pickwindow', 'hide'], ['emoji', 'toggle', b, 'kao']]);
    calls.length = 0;
    routing.dispatch(controllers, 'pickwindow', 'open', a, '', true);
    assert.deepEqual(calls, [['launcher', 'hide'], ['clipboard', 'hide'], ['emoji', 'hide'], ['pickwindow', 'show', a, true]]);
    calls.length = 0;
    routing.dispatch(controllers, 'pickwindow', 'open', a, '');
    assert.deepEqual(calls.at(-1), ['pickwindow', 'show', a, false]);
});

test('close does not depend on monitor availability or affect peers', () => {
    const { controllers, calls } = mockControllers();
    assert.equal(routing.dispatch(controllers, 'clipboard', 'close', null), true);
    assert.deepEqual(calls, [['clipboard', 'hide']]);
    calls.length = 0;
    assert.equal(routing.dispatch(controllers, 'launcher', 'open', null), false);
    assert.equal(routing.dispatch(controllers, 'unknown', 'open', a), false);
    assert.deepEqual(calls, []);
});

test('QML routes standalone commands and screenshot capture through shared router', () => {
    const main = read('Main.qml');
    assert.match(main, /ShellRouter\.handleOverlay\(cmd, targetWidget, arg\)/);
    assert.match(read('screenshot/ScreenshotOverlay.qml'), /ShellRouter\.handleOverlay\("open", "pickwindow", "", null, true\)/);
    assert.match(read('qmldir'), /singleton ShellRouter 1\.0 singletons\/widgetcontrols\/ShellRouter\.qml/);
    for (const name of ['Launcher', 'Clipboard', 'PickWindow', 'Emoji']) {
        assert.match(read('singletons/widgetcontrols/' + name + 'Controller.qml'), /return ScreenResolver\.resolve\(scr\)/);
    }
    const retry = main.slice(main.indexOf('    function executeSwitch('));
    assert.match(retry, /if \(!masterWindow\.screen\) \{\s*let targetScreen = resolveTargetScreen\(\)/);
});
