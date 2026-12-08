const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const qml = path.join(__dirname, '../src/quickshell');
const read = name => fs.readFileSync(path.join(qml, name), 'utf8');
const State = vm.createContext({});
vm.runInContext(read('singletons/system/SurfaceState.js'), State);
const empty = () => Object.create(null);

test('register isolates surface kinds and monitor names', () => {
    const a = {}, b = {}, dock = {};
    let state = State.replaceWindow(empty(), 'bars', 'DP-1', a);
    state = State.replaceWindow(state, 'bars', 'DP-2', b);
    state = State.replaceWindow(state, 'docks', 'DP-1', dock);
    assert.equal(State.windowOf(state, 'bars', 'DP-1'), a);
    assert.equal(State.windowOf(state, 'bars', 'DP-2'), b);
    assert.equal(State.windowOf(state, 'docks', 'DP-1'), dock);
    assert.equal(State.windowOf(state, 'docks', 'DP-2'), null);
    assert.equal(State.replaceWindow(state, 'bars', 'DP-1', a), state);
});

test('late destruction cannot unregister a replacement window', () => {
    const old = {}, replacement = {};
    let state = State.replaceWindow(empty(), 'bars', 'DP-1', old);
    const previous = state;
    state = State.replaceWindow(state, 'bars', 'DP-1', replacement);
    assert.equal(State.windowOf(previous, 'bars', 'DP-1'), old);
    assert.equal(State.removeWindow(state, 'bars', 'DP-1', old), state);
    assert.equal(State.windowOf(state, 'bars', 'DP-1'), replacement);
    state = State.removeWindow(state, 'bars', 'DP-1', replacement);
    assert.equal(State.windowOf(state, 'bars', 'DP-1'), null);
    assert.equal(Object.keys(state).length, 0);
});

test('moving a window removes only its old registration', () => {
    const moved = {}, other = {};
    let state = State.replaceWindow(empty(), 'docks', 'DP-1', moved);
    state = State.replaceWindow(state, 'docks', 'DP-2', other);
    state = State.replaceWindow(state, 'docks', 'DP-3', moved);
    assert.equal(State.windowOf(state, 'docks', 'DP-1'), null);
    assert.equal(State.windowOf(state, 'docks', 'DP-2'), other);
    assert.equal(State.windowOf(state, 'docks', 'DP-3'), moved);
    assert.equal(State.removeWindow(state, 'docks', 'DP-1', moved), state);
});

test('invalid registrations and special output keys do not corrupt the map', () => {
    const state = empty(), window = {};
    for (const [kind, screen, object] of [['', 'DP-1', window], ['bars', '', window], ['bars', 'DP-1', null]]) {
        assert.equal(State.replaceWindow(state, kind, screen, object), state);
    }
    const next = State.replaceWindow(state, 'bars', '__proto__', window);
    assert.equal(State.windowOf(next, 'bars', '__proto__'), window);
    assert.equal(State.windowOf(next, 'bars', 'constructor'), null);
});

test('bar visibility uses live state without discarding legacy fallback', () => {
    assert.equal(State.barHidden(null, false), false);
    assert.equal(State.barHidden(null, true), true);
    assert.equal(State.barHidden({shouldHideForRedact:true}, false), true);
    assert.equal(State.barHidden({isFullscreenActive:true}, false), true);
    assert.equal(State.barHidden({shouldHideForRedact:false,isFullscreenActive:false}, false), false);
    assert.equal(State.barHidden({shouldHideForRedact:false}, true), true);
});

test('live dock length only extends the Quickactions exclusion span', () => {
    assert.equal(State.dockLength(null, 300), 300);
    assert.equal(State.dockLength({initialized:false,dockEnabled:true,dockTotalLength:500},300), 300);
    assert.equal(State.dockLength({initialized:true,dockEnabled:false,dockTotalLength:500},300), 300);
    for (const [length, expected] of [[0,300],[200,300],[500,500],[NaN,300],[Infinity,300]]) {
        assert.equal(State.dockLength({initialized:true,dockEnabled:true,dockTotalLength:length},300), expected);
    }
});

test('bar styles preserve legacy object/string handling', () => {
    for (const [cfg, expected] of [[null,'modular'],[{},'modular'],[{style:'solid'},'solid'],[{style:'custom'},'custom'],[{style:{mode:'fill',solid:true}},'fill'],[{style:{solid:true}},'solid'],[{style:{mode:'solid'}},'solid'],[{style:{fill:true}},'fill'],[{style:{}},'modular']]) {
        assert.equal(State.barStyle(cfg), expected);
    }
});

test('shared popup placement exactly preserves prior axis calculations', () => {
    // Exhaust the original branches, including the SideMusic center offset.
    for (const extent of [160,1080,1920]) for (const size of [80,200,600])
    for (const target of [-5,0,20,extent/2,extent-20,extent+5])
    for (const perpendicular of [false,true]) for (const far of [false,true])
    for (const solid of [false,true]) for (const offset of [0,4,6]) {
        const barHeight=40, margin=solid?0:20, edge=solid&&!perpendicular?16:8;
        let pos;
        if (perpendicular) {
            if (far) {
                const barEdge=target>extent/2?target:extent-barHeight;
                pos=solid?extent-barHeight-size:barEdge-size-margin;
            } else {
                const barEdge=target>0&&target<extent/2?target:barHeight;
                pos=solid?barHeight:barEdge+margin;
            }
        } else pos=target-size/2+offset;
        const expected=Math.max(edge,Math.min(extent-size-edge,pos));
        assert.equal(State.popupAxis(extent,size,target,perpendicular,far,solid,barHeight,margin,edge,offset),expected);
    }
});

test('QML registration and real consumers are wired through declared modules', () => {
    assert.match(read('qmldir'), /singleton SurfaceRegistry 1\.0 singletons\/system\/SurfaceRegistry\.qml/);
    assert.match(read('reusables/qmldir'), /SurfaceRegistration 1\.0 SurfaceRegistration\.qml/);
    assert.match(read('bar/Bar.qml'), /SurfaceRegistration\s*\{\s*kind: "bars"\s*surface: barWindow/);
    assert.match(read('dock/Dock.qml'), /SurfaceRegistration\s*\{\s*kind: "docks"\s*surface: dockWindow/);
    const registration = read('reusables/SurfaceRegistration.qml');
    assert.match(registration, /onScreenNameChanged: updateRegistration\(\)/);
    assert.match(registration, /Component\.onDestruction:[\s\S]*unregisterWindow\(/);
    for (const file of ['Main.qml','notifications/NotificationPopups.qml','dock/Dock.qml','popouts/Osd.qml']) {
        assert.match(read(file), /isBarEffectivelyHidden: SurfaceRegistry\.barHidden\(/);
    }
    assert.match(read('quickactions/Floating.qml'), /SurfaceRegistry\.dockLength\(floatingWidget\.screen, baseLen \* 1\.2\)/);
    assert.match(read('popouts/TrayBase.qml'), /SurfaceRegistry\.popupAxis\(trayMenuWindow\.height[\s\S]*s\(8\), 0\)/);
    assert.match(read('popouts/SideMusicPopout.qml'), /SurfaceRegistry\.popupAxis\(sideMusicPopout\.height[\s\S]*s\(8\), s\(4\)\)/);
});
