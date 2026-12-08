const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const read = p => fs.readFileSync(path.join(__dirname, '..', p), 'utf8');
const policy = vm.createContext({});
vm.runInContext(read('src/quickshell/notifications/NotificationStyle.js'), policy);
const plain = value => JSON.parse(JSON.stringify(value));
const card = read('src/quickshell/notifications/Notification.qml');
const settings = read('src/quickshell/guide/notifications/NotificationsTab.qml');

test('notification styles fall back to classic for absent and invalid values', () => {
    for (const v of [null, undefined, false, 1, {}, [], 'unknown', 'Material']) {
        assert.equal(policy.normalize(v), 'classic');
        assert.equal(policy.resolve({defaultStyle: v}, 'default'), 'classic');
    }
    assert.equal(policy.resolve(null, 'weather'), 'classic');
    assert.equal(policy.resolve({}, 'screenshot'), 'classic');
});

test('per-type settings use upstream identifiers without changing other types', () => {
    const cfg = {defaultStyle: 'material', screenshotStyle: 'christmas', weatherStyle: 'classic', updateStyle: 'christmas', dnd: true};
    for (const t of policy.types) assert.equal(policy.resolve(cfg, t), cfg[t + 'Style']);
    assert.equal(policy.key('invalid'), 'defaultStyle');
    assert.equal(policy.resolve({defaultStyle: 'material'}, 'weather'), 'classic');
    assert.equal(cfg.dnd, true);
});

test('classic geometry is unchanged and new styles have adequate padding', () => {
    assert.deepEqual(plain(policy.metrics('classic')), {radius:0, padding:7, iconRadius:0, iconSize:32});
    for (const name of ['material', 'christmas']) {
        const m = policy.metrics(name);
        assert.ok(m.radius > 0 && m.padding >= 12 && m.iconSize >= 32);
        assert.ok(m.iconRadius < m.iconSize / 2);
    }
    assert.deepEqual(plain(policy.metrics('invalid')), plain(policy.metrics('classic')));
    assert.match(card, /implicitHeight: cardContent\.implicitHeight \+ 2 \* typeRoot\.cardPadding/);
    assert.match(card, /anchors\.margins: typeRoot\.cardPadding/);
});

test('all notification faces select their own style; updater popup keeps existing behavior', () => {
    for (const t of ['Screenshot','Weather','Update']) assert.match(read(`src/quickshell/notifications/types/${t}.qml`), new RegExp(`styleType: "${t.toLowerCase()}"`));
    for (const n of ['Update', 'updater', ' Serpantinum Updater ']) assert.equal(policy.defaultType(n), 'update');
    for (const n of ['', undefined, 'weather', 'updater helper']) assert.equal(policy.defaultType(n), 'default');
    assert.match(read('src/quickshell/notifications/types/Default.qml'), /styleType: Styles\.defaultType\(model \? model\.appName/);
    assert.match(read('src/quickshell/notifications/types/Screenshot.qml'), /radius: faceRoot\.cardRadius/);
});

test('style settings are translated, Nix-declarable and scoped to notifications', () => {
    for (const lang of ['en','pt']) {
        const tr = JSON.parse(read(`src/assets/languages/${lang}.json`)).guide.notifications.styles;
        for (const k of [...policy.styles, ...policy.types, 'desc']) assert.ok(typeof tr[k] === 'string' && tr[k].length > 0, `${lang}.${k}`);
    }
    const nix = read('nix/settings-options.nix');
    for (const t of policy.types) assert.ok(nix.includes(`${t}Style = mkOpt (types.enum [ "classic" "material" "christmas" ])`));
    assert.match(settings, /model: Styles\.types/);
    assert.match(settings, /updateNotifSetting\(Styles\.key\(styleRow\.modelData\), Styles\.styles\[index\]\)/);
    assert.match(settings, /row\.closeStylePopup\(\)/);
});
