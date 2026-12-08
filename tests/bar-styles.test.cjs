const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const read = name => fs.readFileSync(path.join(__dirname, '..', name), 'utf8');
const faces = 'src/quickshell/bar/faces/';
function load(name) {
    const context = vm.createContext({});
    vm.runInContext(read(faces + name), context);
    return context;
}
const geom = load('workspaces/WorkspaceGeometry.js');
const clock = load('timedate/ClockParts.js');

test('hidden workspaces compact visible slots without changing workspace IDs', () => {
    const shown = geom.shownIndices(8, i => [1, 4, 7].includes(i));
    assert.deepEqual(Array.from(shown), [1, 4, 7]);
    assert.equal(geom.length(shown.length, 22, 6), 78);
    assert.equal(geom.center(shown, 4, 22, 6), 39);
    assert.equal(geom.center(shown, 3, 22, 6), -1);
    assert.equal(geom.center([], 0, 22, 6), -1);
    assert.equal(geom.length(0, 22, 6), 0);
    assert.equal(geom.length(1, 22, 6), 22);
});

test('trace beam spans both movement directions and clips when the visible layout shrinks', () => {
    for (const [a, b, max, start, length] of [[11, 67, 78, 11, 56], [67, 11, 78, 11, 56], [67, 11, 22, 11, 11], [-20, 70, 22, 0, 22], [11, 11, 22, 11, 0], [50, 70, 0, 0, 0]]) {
        const actual = geom.beam(a, b, max);
        assert.equal(actual.start, start);
        assert.equal(actual.length, length);
    }
});

test('all visible centers are in bounds across count, scale and hide-empty transitions', () => {
    for (let count = 0; count <= 30; count++) {
        for (let mask = 0; mask < 8; mask++) {
            const shown = geom.shownIndices(count, i => (mask & (1 << (i % 3))) !== 0);
            for (const size of [13, 19, 22, 35]) {
                const length = geom.length(shown.length, size, 6);
                for (let i = 0; i < shown.length; i++) {
                    const center = geom.center(shown, shown[i], size, 6);
                    assert.ok(center >= size / 2 && center <= length - size / 2);
                    if (i > 0) assert.equal(center - geom.center(shown, shown[i - 1], size, 6), size + 6);
                }
            }
        }
    }
});

test('vertical clock keeps configured minutes, seconds, AM/PM and custom formats', () => {
    for (const [input, parts] of [['14:28', ['14', '28']], ['14:28:09', ['14','28','09']], ['2:28 PM', ['2','28','PM']], ['02:28:09 a.m.', ['02','28','09','a.m.']], ['14h28', ['14h28']], ['14', ['14']], ['', []]])
        assert.deepEqual(Array.from(clock.verticalParts(input)), parts);
});

test('registry resolves the new faces in both orientations and retains existing fallback variants', () => {
    const registry = read('src/quickshell/bar/BarModuleRegistry.qml');
    const context = vm.createContext({Qt: {resolvedUrl: file => file}});
    const types = registry.match(/property var types: \(\{([\s\S]*?)\n    \}\)/);
    assert.ok(types);
    vm.runInContext('var types = ({' + types[1] + '});', context);
    // Exercise the actual registry resolver rather than reproducing its fallback.
    for (const name of ['normalizeId', 'variantFaceFile']) {
        const start = registry.indexOf('function ' + name + '(');
        const end = registry.indexOf('\n    }', start) + 6;
        vm.runInContext(registry.slice(start, end), context);
    }
    for (const [module, variant, file] of [['workspaces','morph','MorphFace'],['workspaces','trace','TraceFace'],['timedate','pill','PillFace']]) {
        for (const side of [false,true]) {
            const result = context.variantFaceFile(module, variant, side);
            assert.equal(result, `faces/${module}/${side ? 'Side' : ''}${file}.qml`);
            assert.ok(read('src/quickshell/bar/' + result));
        }
    }
    assert.equal(context.variantFaceFile('workspaces','unknown',false), 'faces/workspaces/PillsFace.qml');
    assert.equal(context.variantFaceFile('timedate','unknown',true), 'faces/timedate/SideClassicFace.qml');
    assert.equal(Object.keys(context.types.workspaces.variants).length,5);
    assert.equal(Object.keys(context.types.timedate.variants).length,4);
});

test('new faces keep the original click path and settings previews, and both languages expose names', () => {
    const shape = read(faces + 'workspaces/WorkspaceShapeFace.qml');
    assert.match(shape, /widget\.focusWorkspace\(slot\.index\)/);
    assert.match(shape, /widget\.isShown\(index\)/);
    assert.match(shape, /widget\.isOccupied\(index\)/);
    assert.doesNotMatch(shape, /Timer\s*\{|Animation\.Infinite|ShaderEffect/);
    assert.doesNotMatch(read(faces + 'timedate/PillFace.qml'), /MouseArea\s*\{|onClicked:/);
    for (const [name, vertical, trace] of [['Morph',false,false],['Trace',false,true],['SideMorph',true,false],['SideTrace',true,true]]) {
        const qml = read(faces + `workspaces/${name}Face.qml`);
        assert.ok(qml.includes(`vertical: ${vertical}`));
        assert.ok(qml.includes(`trace: ${trace}`));
    }
    for (const guide of ['BarModulesTab','BarSideModulesTab']) {
        const source = read(`src/quickshell/guide/bar/${guide}.qml`);
        assert.ok(source.includes('BarModuleRegistry.variantList("workspaces")'));
        assert.ok(source.includes('BarModuleRegistry.variantList("timedate")'));
    }
    for (const lang of ['en','pt']) {
        const entries = JSON.parse(read(`src/assets/languages/${lang}.json`)).guide.bar.modules;
        for (const [mod, key] of [['workspaces','morph'],['workspaces','trace'],['timedate','pill']]) {
            assert.ok(entries[mod].style.name[key]);
            assert.ok(entries[mod].style[key]);
        }
    }
    const nix = read('nix/settings-options.nix');
    assert.match(nix, /workspacesStyle = mkOpt \(types.enum \[ "pills" "numbers" "pacman" "morph" "trace" \]/);
    assert.match(nix, /timeStyle = mkOpt \(types.enum \[ "classic" "material" "badge" "pill" \]/);
});

test('pill ink chooses the higher contrast color for dark and light accents', () => {
    assert.equal(clock.darkInk(0, 0, 0), false);
    assert.equal(clock.darkInk(1, 1, 1), true);
    assert.equal(clock.darkInk(0.1, 0.2, 0.5), false);
    assert.equal(clock.darkInk(0.5, 0.5, 0.5), true);
});
