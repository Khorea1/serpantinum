const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const root = path.join(__dirname, '..');
const read = file => fs.readFileSync(path.join(root, file), 'utf8');
const layout = vm.createContext({});
vm.runInContext(read('src/quickshell/wallpaper/PickerLayout.js'), layout);
const qml = read('src/quickshell/wallpaper/WallpaperPicker.qml');

function method(name) {
    const pattern = new RegExp(`^    function ${name}\\([^\\n]*\\) \\{[\\s\\S]*?^    \\}`, 'm');
    const match = qml.match(pattern);
    assert.ok(match, name);
    return match[0];
}

test('styles are opt-in with a classic fallback', () => {
    for (const value of [null, undefined, 'classic', 'unknown', 3, {}]) assert.equal(layout.style(value), 'classic');
    assert.equal(layout.style('grid'), 'grid');
    assert.equal(layout.style('gallery'), 'gallery');
});

test('columns adapt to the width and protect zero-size views', () => {
    for (const width of [0, 1, 209, -50, Infinity, NaN]) assert.equal(layout.columns(width, 210), 1);
    assert.equal(layout.columns(840, 210), 4);
    assert.equal(layout.columns(839, 210), 3);
    assert.equal(layout.columns(840, 0), 1);
});

test('vertical navigation clamps at partial rows and never wraps', () => {
    assert.equal(layout.moveVertical(3, 7, 5, 1), 6);
    assert.equal(layout.moveVertical(6, 7, 5, -1), 1);
    assert.equal(layout.moveVertical(5, 7, 5, 1), 5);
    assert.equal(layout.moveVertical(2, 7, 5, -1), 2);
    assert.equal(layout.moveVertical(-1, 7, 5, 1), 0);
    assert.equal(layout.moveVertical(0, 0, 5, 1), -1);
    for (let count = 1; count <= 40; count++) for (let cols = 1; cols <= 12; cols++)
        for (let i = 0; i < count; i++) for (const dir of [-1, 1]) {
            const next = layout.moveVertical(i, count, cols, dir);
            assert.ok(next >= 0 && next < count);
        }
});

test('shared apply function respects selection, blocking and video role', () => {
    const calls = [];
    const context = vm.createContext({window: {isApplying: false, isScrollingBlocked: false, applyWallpaper: (...args) => calls.push(args)}, view: {currentIndex: 0}, displayModel: {count: 2, get: i => [{fileName: 'one.png', isVideo: false}, {fileName: 'two.webm', isVideo: true}][i]}});
    vm.runInContext(method('applySelection'), context);
    context.applySelection();
    context.view.currentIndex = 1; context.applySelection();
    context.window.isApplying = true; context.applySelection();
    context.window.isApplying = false; context.window.isScrollingBlocked = true; context.applySelection();
    context.window.isScrollingBlocked = false; context.view.currentIndex = -1; context.applySelection();
    assert.deepEqual(calls, [['one.png', false], ['two.webm', true]]);
});

test('view switching preserves bounded selection and resets shared preview', () => {
    const calls = [];
    const oldView = {currentIndex: 8};
    const newView = {currentIndex: -1, forceLayout: () => calls.push('layout')};
    const context = vm.createContext({PickerLayout: layout, Config: {getSetting: () => 'gallery'}, classicView: oldView, alternateView: newView, displayModel: {count: 3}, window: {isModelChanging: false, resetPreviewPlayer: () => calls.push('stop'), centerSelection: i => calls.push(i)}});
    context.pickerStyle = 'classic';
    Object.defineProperty(context, 'view', {get: () => context.pickerStyle === 'classic' ? oldView : newView});
    vm.runInContext(method('refreshPickerStyle'), context);
    context.refreshPickerStyle();
    assert.equal(context.pickerStyle, 'gallery');
    assert.equal(newView.currentIndex, 2);
    assert.deepEqual(calls, ['stop', 'layout', 2]);
    assert.equal(context.window.isModelChanging, false);
    context.refreshPickerStyle();
    assert.equal(calls.length, 3);
});

test('both views share the display model, selection and original apply path', () => {
    assert.match(qml, /readonly property var view: isClassic \? classicView : alternateView/);
    assert.match(qml, /id: classicView[\s\S]*?model: window.isClassic \? displayModel : null/);
    assert.match(qml, /id: alternateView[\s\S]*?model: window.isClassic \? null : displayModel/);
    assert.match(qml, /flow: window.isGallery \? GridView.FlowTopToBottom : GridView.FlowLeftToRight/);
    assert.match(qml, /onDoubleClicked: \{[\s\S]*?window.applySelection\(\)/);
    assert.match(qml, /id: galleryVideo/);
    assert.match(qml, /function setWallpaperOnMonitors\(/);
    assert.match(qml, /onCurrentIndexChanged: if \(window.isClassic\) window.selectionChanged\(currentIndex\)/);
});

test('settings, declarative options and localized labels use the upstream key', () => {
    const guide = read('src/quickshell/guide/theme/ThemeTab.qml');
    assert.match(guide, /Config.setSetting\("wallpaperPicker.style", styleIds\[index\]\)/);
    assert.match(read('nix/settings-options.nix'), /types.enum \[ "classic" "grid" "gallery" \]/);
    for (const lang of ['en', 'pt']) {
        const data = JSON.parse(read(`src/assets/languages/${lang}.json`));
        for (const key of ['picker_title','picker_desc','picker_classic','picker_grid','picker_gallery']) assert.ok(data.guide.theme.wallpaper[key]);
        assert.ok(data.wallpaper.picker.apply);
    }
});
