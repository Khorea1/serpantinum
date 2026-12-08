const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const load = name => {
    const context = vm.createContext({});
    const source = fs.readFileSync(path.join(__dirname, '../src/quickshell/singletons/system', name + '.js'), 'utf8');
    vm.runInContext(source.replace(/^\.pragma library\s*/m, ''), context);
    return context;
};
const plain = value => JSON.parse(JSON.stringify(value));
const niri = load('NiriWorkspaceState');
const sway = load('SwayTree');
const matcher = load('AppMatcherInternal');
const tracker = load('WindowTrackerModel');
const win = (id, props = {}) => ({ type: 'con', id, app_id: 'org.example.Editor', name: 'Document', shell: 'xdg_shell', ...props });
const ws = (id, num, nodes = [], props = {}) => ({ type: 'workspace', id, num, name: String(num), nodes, ...props });
const output = (name, active, nodes) => ({ type: 'output', name, focus: [active], nodes });
const tree = (...nodes) => ({ type: 'root', nodes });

function niriSnapshot() {
    let state = niri.reduce(niri.emptyState(), { WorkspacesChanged: { workspaces: [
        { id: 40, idx: 1, output: 'DP-1', is_active: true, is_focused: true, active_window_id: 0 },
        { id: 80, idx: 1, output: 'DP-2', is_active: true, is_focused: false, active_window_id: 2 }
    ] } });
    return niri.reduce(state, { WindowsChanged: { windows: [
        { id: 0, app_id: 'editor', workspace_id: 40, is_focused: true },
        { id: 2, app_id: 'editor', workspace_id: 80, is_focused: false }
    ] } });
}

test('Niri focus changes and layer-shell focus loss replace old focus, including id zero', () => {
    const original = niriSnapshot();
    let state = niri.reduce(original, { WindowFocusChanged: { id: 2 } });
    assert.equal(state.windows[0].is_focused, false);
    assert.equal(state.windows[2].is_focused, true);
    assert.equal(original.windows[0].is_focused, true);
    state = niri.reduce(state, { WindowFocusChanged: { id: null } });
    assert.equal(Object.values(state.windows).some(w => w.is_focused), false);
    state = niri.reduce(state, { WindowFocusChanged: { id: 0 } });
    assert.equal(state.windows[0].is_focused, true);
});

test('a newly focused Niri window clears focus on existing windows', () => {
    const original = niriSnapshot();
    const state = niri.reduce(original, { WindowOpenedOrChanged: { window: { id: 3, workspace_id: 40, is_focused: true } } });
    assert.deepEqual(Object.values(state.windows).filter(w => w.is_focused).map(w => w.id), [3]);
    assert.equal(original.windows[0].is_focused, true);
});

test('Niri incremental layout, urgency and focus timestamps preserve unrelated window metadata', () => {
    const original = niriSnapshot();
    let state = niri.reduce(original, { WindowLayoutsChanged: { changes: [[0, { window_size: [640, 480] }], [999, {}]] } });
    state = niri.reduce(state, { WindowUrgencyChanged: { id: 0, urgent: true } });
    state = niri.reduce(state, { WindowFocusTimestampChanged: { id: 0, focus_timestamp: { secs: 10, nanos: 42 } } });
    assert.deepEqual(plain(state.windows[0]), { id: 0, app_id: 'editor', workspace_id: 40, is_focused: true,
        layout: { window_size: [640, 480] }, is_urgent: true, focus_timestamp: { secs: 10, nanos: 42 } });
    assert.equal(state.windows[999], undefined);
    assert.equal(original.windows[0].layout, undefined);
    assert.equal(state.windows[2], original.windows[2]);
});

test('Niri normalization keeps duplicate workspace indices on their actual outputs', () => {
    const windows = tracker.niriWindows(niriSnapshot());
    assert.deepEqual(plain(windows.map(w => [w.nativeId, w.workspace, w.output, w.focused])), [
        [0, 0, 'DP-1', true], [2, 0, 'DP-2', false]
    ]);
    let state = niri.reduce(niriSnapshot(), { WorkspacesChanged: { workspaces: [] } });
    assert.equal(tracker.niriWindows(state)[0].output, '');
    assert.equal(tracker.niriWindows(state)[0].workspace, -1);
});

test('Sway tracks tiled and floating XWayland windows and leaves empty visible workspaces unoccupied', () => {
    const state = sway.fromTree(tree(
        output('DP-1', 10, [ws(10, 1, [win(100, { focused: true })]), ws(20, 2, [], {
            floating_nodes: [win(200, { app_id: null, window_properties: { class: 'WineApp' } })]
        })]),
        output('DP-2', 30, [ws(30, 3)])
    ));
    assert.equal(state.windows[1].appId, 'WineApp');
    assert.equal(state.windows[1].visible, false);
    assert.equal(state.outputs['DP-1'].occupied[0], true);
    assert.equal(state.outputs['DP-1'].occupied[1], true);
    assert.equal(state.outputs['DP-1'].busy, true);
    assert.equal(state.outputs['DP-2'].activeIndex, 2);
    assert.equal(!!state.outputs['DP-2'].busy, false);
    assert.deepEqual(plain(state.outputs['DP-2'].occupied), {});
});

test('Sway visible empty workspaces are selected by output focus stacks, not global focus', () => {
    const state = sway.fromTree(tree(
        output('DP-1', 20, [ws(10, 1, [win(100)]), ws(20, 2)]),
        output('DP-2', 30, [ws(30, 3, [], { focused: true })])
    ));
    assert.equal(state.outputs['DP-1'].activeIndex, 1);
    assert.equal(state.outputs['DP-1'].activeWorkspaceId, 20);
    assert.equal(!!state.outputs['DP-1'].busy, false);
    assert.equal(state.activeIndex, 2);
    assert.equal(state.windows[0].visible, false);
});

test('Sway named workspaces still drive occupancy and fullscreen without invented numeric indices', () => {
    const state = sway.fromTree(tree(output('DP-1', 10, [
        ws(10, -1, [win(100, { fullscreen_mode: 1 })], { name: 'chat' }),
        ws(20, -1, [win(200, { fullscreen_mode: 1 })], { name: 'mail' })
    ])));
    assert.equal(state.outputs['DP-1'].activeIndex, -1);
    assert.equal(state.outputs['DP-1'].busy, true);
    assert.equal(state.windows[0].workspaceLabel, 'chat');
    assert.equal(state.windows[1].visible, false);
    assert.equal(tracker.fullscreenFor(state.windows, 'DP-1', -1), true);
    const otherWorkspaceOnly = state.windows.filter(w => w.nativeId === 200);
    assert.equal(tracker.fullscreenFor(otherWorkspaceOnly, 'DP-1', -1), false);
});

test('Sway inherited container fullscreen is output-local; global fullscreen reaches every output', () => {
    const layout = mode => tree(output('DP-1', 10, [ws(10, 1, [
        { type: 'con', id: 90, fullscreen_mode: mode, nodes: [win(100)] }
    ])]), output('DP-2', 20, [ws(20, 2)]));
    let state = sway.fromTree(layout(1));
    assert.equal(tracker.fullscreenFor(state.windows, 'DP-1', 0), true);
    assert.equal(tracker.fullscreenFor(state.windows, 'DP-2', 1), false);
    state = sway.fromTree(layout(2));
    assert.equal(tracker.fullscreenFor(state.windows, 'DP-2', 1), true);
});

test('Sway scratchpad and anonymous native windows remain trackable without fake output occupancy', () => {
    const state = sway.fromTree(tree(
        output('__i3', 9, [ws(9, -1, [win(100)], { name: '__i3_scratch' })]),
        output('__proto__', 10, [ws(10, 1, [win(200, { app_id: null, pid: 123 })])])
    ));
    assert.equal(state.windows[0].output, '');
    assert.equal(state.windows[0].visible, false);
    assert.equal(state.windows[1].appId, '');
    assert.equal(state.outputs['__proto__'].busy, true);
    assert.equal(sway.outputFor(state, 'constructor').activeIndex, -1);
    const replaced = sway.fromTree(tree());
    assert.equal(replaced.windows.length, 0);
    assert.equal(sway.outputFor(replaced, '__proto__').activeIndex, -1);
});

test('desktop matching prioritizes exact IDs over startup classes, executable and name aliases', () => {
    const index = matcher.buildIndex([
        { id: 'org.example.Editor.desktop', startupClass: 'EditorWindow', command: ['/usr/bin/edit'], name: 'Editor' },
        { id: 'edit.desktop', startupClass: 'Other', command: ['env'], name: 'EditorWindow' },
        { id: 'hidden.desktop', noDisplay: true, startupClass: 'HiddenApp', command: ['flatpak'] }
    ]);
    for (const [input, expected] of [
        ['ORG.EXAMPLE.EDITOR.desktop', 'org.example.editor'], ['editorwindow', 'org.example.editor'],
        ['edit', 'edit'], ['HiddenApp', 'hidden'], ['env', 'env'], ['flatpak', 'flatpak']
    ]) assert.equal(matcher.resolve(index, input), expected);
    assert.equal(index.entries.hidden.noDisplay, true);
});

test('desktop matching cannot resolve inherited object properties as applications', () => {
    let index = matcher.buildIndex([{ id: '__proto__.desktop', name: 'Special' }]);
    assert.equal(matcher.resolve(index, '__proto__'), '__proto__');
    assert.equal(index.entries['__proto__'].name, 'Special');
    assert.equal(matcher.resolve(index, 'constructor'), 'constructor');
    index = matcher.buildIndex([]);
    assert.equal(index.entries['__proto__'], undefined);
});

test('matching groups windows across app aliases and cycles rather than launching another copy', () => {
    const index = matcher.buildIndex([{ id: 'org.example.Editor.desktop', startupClass: 'editor' }]);
    const windows = tracker.normalize([
        { nativeId: 0, appId: 'editor', focused: true },
        { nativeId: 2, appId: 'org.example.Editor', focused: false },
        { nativeId: 3, appId: '', focused: false },
        { nativeId: 4, appId: '', focused: false }
    ], 'niri', app => matcher.resolve(index, app));
    const groups = tracker.groupWindows(windows);
    const group = groups['org.example.editor'];
    assert.equal(group.count, 2);
    assert.equal(group.focused, true);
    assert.equal(group.activeWindow.nativeId, 0);
    assert.equal(tracker.nextWindow(group).nativeId, 2);
    assert.equal(groups['win:niri:3'].count, 1);
    assert.equal(groups['win:niri:4'].count, 1);
    assert.equal(tracker.nextWindow(null), null);
});

test('window actions address the actual window and use argv, including Niri id zero', () => {
    assert.deepEqual(plain(tracker.commandFor('niri', 'focus', 0)), ['niri', 'msg', 'action', 'focus-window', '--id', '0']);
    assert.deepEqual(plain(tracker.commandFor('niri', 'close', 10)), ['niri', 'msg', 'action', 'close-window', '--id', '10']);
    assert.deepEqual(plain(tracker.commandFor('sway', 'focus', 10)), ['swaymsg', '[con_id=10] focus']);
    assert.deepEqual(plain(tracker.commandFor('sway', 'close', 10)), ['swaymsg', '[con_id=10] kill']);
    for (const id of [null, undefined, -1, 1.5, '10; exec bad', NaN]) {
        assert.equal(tracker.commandFor('sway', 'focus', id), null);
        assert.equal(tracker.commandFor('niri', 'close', id), null);
    }
});

test('reverse-DNS app IDs can match a legacy unqualified desktop filename', () => {
    const index = matcher.buildIndex([
        { id: 'firefox.desktop', startupClass: 'Firefox', command: ['firefox'] },
        { id: 'org.mozilla.firefox.desktop', startupClass: 'FirefoxNightly', command: ['firefox-nightly'] }
    ]);
    assert.equal(matcher.resolve(index, 'org.mozilla.firefox'), 'org.mozilla.firefox');
    assert.equal(matcher.resolve(index, 'org.mozilla.firefox-nightly'), 'org.mozilla.firefox');
    const legacy = matcher.buildIndex([{ id: 'firefox.desktop', startupClass: 'Firefox' }]);
    assert.equal(matcher.resolve(legacy, 'org.mozilla.firefox'), 'firefox');
});

test('fullscreen windows with unknown workspace visibility cannot hide another workspace', () => {
    const windows = [{ output: 'DP-1', workspace: -1, fullscreen: true }];
    assert.equal(tracker.fullscreenFor(windows, 'DP-1', 0), false);
    assert.equal(tracker.fullscreenFor(windows, 'DP-1', -1), false);
    windows[0].visible = true;
    assert.equal(tracker.fullscreenFor(windows, 'DP-1', -1), true);
});
