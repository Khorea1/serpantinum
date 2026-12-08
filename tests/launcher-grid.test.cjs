const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const root = path.join(__dirname, '..');
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
const grid = vm.createContext({});
vm.runInContext(read('src/quickshell/launcher/GridLayout.js'), grid);

test('grid opt-in leaves files, emoji and command/calculation results in their existing views', () => {
    for (const layout of ['list', undefined, 'invalid']) assert.equal(grid.active(layout, 0, false), false);
    assert.equal(grid.active('grid', 0, false), true);
    assert.equal(grid.active('grid', 0, true), false);
    for (const tab of [1, 2]) assert.equal(grid.active('grid', tab, false), false);
});

test('columns fit narrow windows and reject invalid settings', () => {
    assert.equal(grid.columnsFor(572, 5, 76), 5);
    assert.equal(grid.columnsFor(292, 10, 76), 3);
    assert.equal(grid.columnsFor(50, 5, 76), 1);
    assert.equal(grid.columnsFor(1000, 'invalid', 76), 5);
    assert.equal(grid.columnsFor(2000, 100, 76), 10);
});

test('rows respect result count, screen height and configured maximum', () => {
    assert.equal(grid.visibleRows(0, 5, 3, 500, 84), 0);
    assert.equal(grid.visibleRows(7, 5, 3, 500, 84), 2);
    assert.equal(grid.visibleRows(100, 5, 3, 500, 84), 3);
    assert.equal(grid.visibleRows(100, 5, 8, 200, 84), 2);
    assert.equal(grid.visibleRows(100, 5, 0, 1000, 84), 3);
});

test('grid movement handles empty, singleton and incomplete final rows', () => {
    assert.equal(grid.move(0, 0, 5, 'down'), -1);
    assert.equal(grid.move(-1, 4, 5, 'down'), 0);
    for (const dir of ['down','up','left','right']) assert.equal(grid.move(0, 1, 5, dir), 0);
    assert.equal(grid.move(3, 7, 5, 'down'), 6);
    assert.equal(grid.move(5, 7, 5, 'down'), 5);
    assert.equal(grid.move(6, 7, 5, 'up'), 1);
    assert.equal(grid.move(2, 7, 5, 'up'), 2);
    assert.equal(grid.move(4, 7, 5, 'right'), 5);
    assert.equal(grid.move(5, 7, 5, 'left'), 4);
});

test('every navigation transition stays within model bounds', () => {
    for (let count = 1; count <= 30; count++)
        for (let cols = 1; cols <= 10; cols++)
            for (let i = 0; i < count; i++)
                for (const dir of ['down','up','left','right']) {
                    const next = grid.move(i, count, cols, dir);
                    assert.ok(next >= 0 && next < count);
                }
});

test('QML connects the grid to the original model and activation path', () => {
    const qml = read('src/quickshell/launcher/Launcher.qml');
    assert.match(qml, /id: appGrid[\s\S]*?model: visible \? appModel : null/);
    assert.match(qml, /specialQuery = rawTrimmed\.startsWith\(">"\) \|\| mathResult !== null/);
    assert.match(qml, /appList\.currentIndex = AppGridLayout\.move\(appList\.currentIndex, appModel\.count, gridColumns, direction\)/);
    assert.match(qml, /id: gridMouse[\s\S]*?launcherWindow\.activateIndex\(index\)/);
    assert.match(qml, /activateIndex\(appList\.currentIndex\)/);
    assert.match(qml, /id: appList[\s\S]*?visible: launcherWindow.currentTabIndex !== 2 && !launcherWindow.appGridActive/);
});

test('settings and translations expose all four upstream grid options', () => {
    const guide = read('src/quickshell/guide/LauncherTab.qml');
    const nix = read('nix/settings-options.nix');
    for (const key of ['appLayout', 'gridColumns', 'gridRows', 'gridShowNames']) {
        assert.ok(guide.includes(`updateLauncherSetting("${key}"`), key);
        assert.ok(nix.includes(`${key} = mkOpt`), key);
    }
    for (const lang of ['en', 'pt']) {
        const entries = JSON.parse(read(`src/assets/languages/${lang}.json`)).guide.launcher.grid;
        for (const key of ['title','desc','columns','columns_desc','rows','rows_desc','names','names_desc']) assert.ok(entries[key], `${lang}.${key}`);
    }
});
