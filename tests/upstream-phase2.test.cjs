const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const vm = require('node:vm');
const { spawnSync } = require('node:child_process');

const root = path.join(__dirname, '../src/quickshell');
const read = name => fs.readFileSync(path.join(root, name), 'utf8');
const model = name => {
    const context = vm.createContext({});
    vm.runInContext(read(`singletons/system/${name}.js`).replace(/^\.pragma library\s*/, ''), context);
    return context;
};
const plain = value => JSON.parse(JSON.stringify(value));

test('I18n loader handles literal paths and all shipped language dictionaries', () => {
    const source = read('singletons/system/I18n.qml');
    const command = source.match(/`(jq -n [^`]+)`/)[1];
    const temporary = fs.mkdtempSync(path.join(os.tmpdir(), 'serp-i18n-'));
    try {
        const dir = path.join(temporary, "languages ' $(false)");
        fs.symlinkSync(path.join(__dirname, '../src/assets/languages'), dir, 'dir');
        const result = spawnSync('bash', ['-c', command, 'serpantinum-i18n', dir], {
            encoding: 'utf8', maxBuffer: 4 * 1024 * 1024
        });
        assert.ifError(result.error);
        assert.equal(result.status, 0, result.stderr);
        const data = JSON.parse(result.stdout);
        assert.deepEqual(Object.keys(data).sort(), fs.readdirSync(dir).filter(x => x.endsWith('.json')).map(x => x.slice(0, -5)).sort());
        assert.equal(data.en.guide.theme_editor.edit_title, 'Edit color theme');
        assert.equal(data.pt.guide.theme_editor.edit_title, 'Editar tema de cor');
        const editor = read('guide/theme/ThemeEditor.qml');
        const keys = JSON.parse(editor.match(/readonly property var colorKeys: (\[[\s\S]*?\])/)[1]);
        const aliases = JSON.parse(editor.match(/readonly property var colorTranslationKeys: \((\{[\s\S]*?\})\)/)[1]);
        for (const key of keys) {
            assert.equal(typeof data.en.guide.theme_editor.colors[aliases[key] || key], 'string', key);
            assert.equal(typeof data.pt.guide.theme_editor.colors[aliases[key] || key], 'string', key);
        }
    } finally { fs.rmSync(temporary, { recursive: true, force: true }); }
});

test('I18n uses English and explicit fallbacks and literal placeholder values', () => {
    const source = read('singletons/system/I18n.qml');
    const context = vm.createContext({ root: { isReady: false, currentLang: 'pt', translations: {
        en: { group: { example: '{name}: {name} {other}', english: 'English' } },
        pt: { group: { local: 'Português' } }
    } } });
    for (const name of ['resolveKey', 't']) {
        const fn = source.match(new RegExp(`    function ${name}\\([^\\n]+\\n[\\s\\S]*?\\n    }`));
        assert.ok(fn, name);
        vm.runInContext(fn[0], context);
    }
    assert.equal(context.t('missing', 'Fallback'), 'Fallback');
    assert.equal(context.t('group.local'), 'group.local');
    context.root.isReady = true;
    assert.equal(context.t('group.local'), 'Português');
    assert.equal(context.t('group.english'), 'English');
    assert.equal(context.t('missing'), 'missing');
    assert.equal(context.t('missing', 'Fallback'), 'Fallback');
    assert.equal(context.t('group.example', { name: '$&{other}', other: 'literal' }), '$&{other}: $&{other} literal');
});

test('battery state suppresses startup-full alerts but re-arms after discharging', () => {
    const battery = model('BatteryNotificationState');
    const now = 100000;
    let result = battery.evaluate(battery.initialState(), 100, true, true, now);
    assert.equal(result.event, '');
    assert.equal(result.state.notifiedFull, true);
    let state = battery.restore(JSON.stringify(result.state));
    assert.equal(battery.evaluate(state, 100, true, true, now + 1).event, '');
    state = battery.evaluate(state, 96, false, false, now + 2).state;
    assert.equal(state.notifiedFull, true);
    state = battery.evaluate(state, 94, false, false, now + 3).state;
    result = battery.evaluate(state, 100, true, true, now + 4);
    assert.equal(result.event, 'full');
    assert.equal(result.state.notifiedFull, false);
    state = battery.acknowledge(result.state, result.event, now + 4);
    assert.equal(battery.evaluate(state, 100, true, true, now + 5).event, '');
});

test('battery escalation bypasses global cooldown and deferred alerts remain pending', () => {
    const battery = model('BatteryNotificationState');
    let result = battery.evaluate(battery.initialState(), 20, false, false, 100000);
    assert.equal(result.event, 'low');
    let state = battery.acknowledge(result.state, 'low', 100000);
    state = battery.restore(JSON.stringify(state));
    assert.equal(battery.evaluate(state, 19, false, false, 100001).event, '');
    result = battery.evaluate(state, 5, false, false, 100002);
    assert.equal(result.event, 'critical');
    assert.equal(result.delay, 0);
    state = battery.acknowledge(result.state, 'critical', 100002);
    assert.equal(battery.evaluate(state, 5, false, false, 100003).event, '');
    state = battery.evaluate(state, 26, false, false, 100004).state;
    result = battery.evaluate(state, 5, false, false, 100005);
    assert.equal(result.event, 'critical');
    assert.equal(result.delay, 59997);
    assert.equal(result.state.notifiedCritical, false);
    result = battery.evaluate(result.state, 5, false, false, 160002);
    assert.equal(result.delay, 0);
    assert.equal(result.event, 'critical');
    assert.equal(battery.restore('invalid').initialized, false);
});

function niriSnapshot(niri) {
    let state = niri.emptyState();
    state = niri.reduce(state, { WorkspacesChanged: { workspaces: [
        { id: 41, idx: 1, output: 'DP-1', is_active: true, is_focused: true, active_window_id: 10 },
        { id: 42, idx: 2, output: 'DP-1', is_active: false, is_focused: false, active_window_id: null },
        { id: 51, idx: 1, output: 'DP-2', is_active: true, is_focused: false, active_window_id: null },
        { id: 52, idx: 2, output: 'DP-2', is_active: false, is_focused: false, active_window_id: null }
    ] } });
    return niri.reduce(state, { WindowsChanged: { windows: [{ id: 10, workspace_id: 41 }] } });
}

test('Niri uses workspace IDs and scopes overlapping indices to each output', () => {
    const niri = model('NiriWorkspaceState');
    const state = niriSnapshot(niri);
    const summary = niri.summarize(state);
    const dp1 = niri.outputFor(summary, 'DP-1');
    const dp2 = niri.outputFor(summary, 'DP-2');
    assert.equal(dp1.activeIndex, 0);
    assert.equal(dp2.activeIndex, 0);
    assert.equal(dp1.occupied[0], true);
    assert.equal(dp2.occupied[0], undefined);
    assert.equal(dp1.maxIndex, 1);
    assert.equal(niri.outputFor(summary, 'missing').activeIndex, -1);
    assert.equal(niri.outputFor(summary, '').activeIndex, 0);
});

test('Niri incremental activation, move, close and hotplug replace stale state', () => {
    const niri = model('NiriWorkspaceState');
    let state = niriSnapshot(niri);
    state = niri.reduce(state, { WorkspaceActivated: { id: 52, focused: true } });
    let summary = niri.summarize(state);
    assert.equal(niri.outputFor(summary, 'DP-1').activeIndex, 0);
    assert.equal(niri.outputFor(summary, 'DP-2').activeIndex, 1);
    assert.equal(niri.outputFor(summary, '').activeIndex, 1);
    state = niri.reduce(state, { WindowOpenedOrChanged: { window: { id: 10, workspace_id: 52 } } });
    summary = niri.summarize(state);
    assert.equal(niri.outputFor(summary, 'DP-1').occupied[0], undefined);
    assert.equal(niri.outputFor(summary, 'DP-2').occupied[1], true);
    state = niri.reduce(state, { WindowClosed: { id: 10 } });
    assert.equal(niri.outputFor(niri.summarize(state), 'DP-2').occupied[1], undefined);
    state = niri.reduce(state, { WorkspacesChanged: { workspaces: [{ id: 41, idx: 1, output: 'DP-1', is_active: true, is_focused: true }] } });
    assert.equal(niri.outputFor(niri.summarize(state), 'DP-2').activeIndex, -1);
    assert.equal(niri.reduce(state, { UnrelatedEvent: {} }), state);
});

test('Niri keyboard events and new connection discard prior layout and workspaces', () => {
    const niri = model('NiriWorkspaceState');
    let state = niriSnapshot(niri);
    state = niri.reduce(state, { KeyboardLayoutsChanged: { keyboard_layouts: { names: ['English (US)', 'Portuguese'], current_idx: 0 } } });
    state = niri.reduce(state, { KeyboardLayoutSwitched: { idx: 1 } });
    assert.equal(state.keyboardReady, true);
    assert.equal(state.keyboardLayouts[state.keyboardIndex], 'Portuguese');
    state = niri.emptyState();
    assert.equal(state.keyboardReady, false);
    assert.equal(state.workspacesReady, false);
    assert.equal(state.windowsReady, false);
    assert.deepEqual(plain(niri.outputFor(niri.summarize(state), 'DP-1').occupied), {});
});

test('Niri stream is stopped without subscribers and restarted only on demand', () => {
    const source = read('singletons/system/NiriState.qml');
    const wanted = source.match(/    onWantedChanged: \{\n([\s\S]*?)\n    \}/)[1];
    const exited = source.match(/        onExited: \{\n([\s\S]*?)\n        \}/)[1];
    const trigger = source.match(/        onTriggered: \{\n([\s\S]*?)\n        \}/)[1];
    const context = vm.createContext({
        Model: model('NiriWorkspaceState'),
        eventStream: { running: false },
        restartTimer: { pending: false, stop() { this.pending = false; }, restart() { this.pending = true; } },
        root: { wanted: false, state: null }
    });
    context.root.wanted = true;
    vm.runInContext(wanted, context);
    assert.equal(context.eventStream.running, true);
    context.root.state = niriSnapshot(context.Model);
    context.eventStream.running = false;
    vm.runInContext(exited, context);
    assert.equal(context.restartTimer.pending, true);
    assert.equal(context.root.state.workspacesReady, false);
    vm.runInContext(trigger, context);
    assert.equal(context.eventStream.running, true);
    context.root.wanted = false;
    vm.runInContext(wanted, context);
    assert.equal(context.eventStream.running, false);
    assert.equal(context.restartTimer.pending, false);
    vm.runInContext(exited, context);
    vm.runInContext(trigger, context);
    assert.equal(context.restartTimer.pending, false);
    assert.equal(context.eventStream.running, false);
});
