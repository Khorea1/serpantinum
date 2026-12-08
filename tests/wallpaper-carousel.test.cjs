const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const vm = require('node:vm');
const { execFileSync } = require('node:child_process');
const read = p => fs.readFileSync(path.join(__dirname, '..', p), 'utf8');
const policy = vm.createContext({});
vm.runInContext(read('src/quickshell/wallpaper/CarouselPolicy.js'), policy);
const plain = value => JSON.parse(JSON.stringify(value));
const qml = read('src/quickshell/wallpaper/WallpaperCarousel.qml');
function method(name) {
    const found = qml.match(new RegExp(`^    function ${name}\\([^\\n]*\\) \\{[\\s\\S]*?^    \\}`, 'm'));
    assert.ok(found, name);
    return found[0];
}

test('interval is bounded and malformed configuration falls back', () => {
    for (const value of [null, undefined, '10', NaN, Infinity, false, {}]) assert.equal(policy.interval(value), 1800);
    assert.equal(policy.interval(-1), 10);
    assert.equal(policy.interval(604801), 604800);
    assert.equal(policy.interval(30.6), 31);
});

test('independent monitor deadlines follow applied wallpapers, hotplug and manual clears', () => {
    let s = policy.sync({}, ['DP-1', 'eDP-1'], {'DP-1': 'a', 'eDP-1': 'b'}, 100, 10000);
    assert.equal(s['DP-1'].due, 10100);
    s = policy.record(s, 'DP-1', 'c', 400, 10000);
    assert.deepEqual(plain(s['DP-1']), { due: 10400, seen: ['a', 'c'] });
    assert.deepEqual(plain(s['eDP-1']), { due: 10100, seen: ['b'] });
    s = policy.record(s, 'DP-1', '', 500, 10000);
    assert.deepEqual(plain(s['DP-1']), { due: 10500, seen: [] });
    s = policy.sync(s, ['DP-1', 'HDMI-1'], {}, 600, 10000);
    assert.equal(s['eDP-1'], undefined);
    assert.equal(s['HDMI-1'].due, 10600);
    assert.equal(s['DP-1'].due, 10500);
    assert.equal(policy.nextDelay(s, 10000), 500);
    assert.equal(policy.nextDelay(s, 11000), 250);
    assert.equal(policy.nextDelay({}, 0), 60000);
    assert.equal(policy.nextDelay({'DP-1': {due: 100000}}, 0), 60000);
});

test('random rotation uses every alternative once, then starts a new cycle', () => {
    let current = 'a', seen = ['a'];
    for (const expected of ['b', 'c', 'd', 'a']) {
        const result = policy.pick(['a', 'b', 'c', 'd', 'b'], seen, current, 0);
        assert.equal(result.path, expected);
        // Only successful application records the image.
        assert.ok(!result.seen.includes(expected));
        seen = [...result.seen, expected];
        current = expected;
    }
    assert.equal(policy.pick(['a'], ['a'], 'a', 0).path, '');
    assert.equal(policy.pick([], ['a'], 'a', 0).path, '');
    assert.deepEqual(plain(policy.pick(['b'], ['deleted'], 'a', 0.9)), {path:'b', seen:[]});
});

test('scan snapshots reject changed, busy and removed monitors', () => {
    const snapshot = ['DP-1', 'DP-2', 'DP-3', 'DP-4'].map(output => ({output, revision: 1}));
    const valid = policy.eligible(snapshot, ['DP-1', 'DP-2', 'DP-3'], n => n === 'DP-2' ? 2 : 1, n => n === 'DP-3');
    assert.deepEqual(plain(valid), [{output:'DP-1', revision:1}]);
});

test('directory scanner preserves literal paths and filters supported local media', t => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'carousel space '));
    t.after(() => fs.rmSync(dir, {recursive:true, force:true}));
    const images = ['a.JPG', "a 'quote'\nname.png", 'z.webp', 'b.bmp'];
    for (const name of [...images, 'movie.MP4', 'skip.svg', 'notes.txt']) fs.writeFileSync(path.join(dir, name), 'test');
    fs.mkdirSync(path.join(dir, 'folder.jpg'));
    fs.writeFileSync(path.join(dir, 'folder.jpg', 'nested.png'), 'test');
    fs.symlinkSync('a.JPG', path.join(dir, 'link.jpeg'));
    fs.symlinkSync('missing', path.join(dir, 'broken.png'));
    const script = path.join(__dirname, '../src/scripts/wallpaper/carousel_files.py');
    const scan = (...args) => JSON.parse(execFileSync('python3', [script, ...args], {encoding:'utf8'}));
    const expected = [...images, 'link.jpeg'].map(name => path.join(dir, name)).sort();
    assert.deepEqual(scan('--', dir), expected);
    assert.deepEqual(scan('--videos', '--', dir), [...expected, path.join(dir, 'movie.MP4')].sort());
    assert.deepEqual(scan('--', path.join(dir,'missing')), []);
});

test('actual scan completion uses existing queue and refuses disabled or stale results', () => {
    const requests = [], scheduled = [];
    const context = vm.createContext({
        Policy:policy, enabledByConfig:true, scanGeneration:1, generation:1, files:['a','b'],
        snapshot:[{output:'DP-1', revision:2},{output:'DP-2', revision:1}],
        states:{'DP-1':{due:100,seen:['a']},'DP-2':{due:100,seen:[]}},
        screenNames:()=>['DP-1','DP-2'], busy:()=>false,
        Wallpaper:{revisionFor:()=>2,getWallpaperPath:()=> 'a',requestWallpaper:(...a)=>requests.push(a)},
        Qt:{callLater:f=>scheduled.push(f)},root:{schedule:()=>{}}
    });
    vm.runInContext(method('completeScan'), context);
    context.completeScan(0);
    assert.deepEqual(requests,[['DP-1','b','fade']]);
    assert.deepEqual(plain(context.states['DP-1'].seen), ['a']);
    for (const [enabled, generation, code] of [[false,1,0],[true,2,0],[true,1,1]]) {
        context.snapshot=[{output:'DP-1',revision:2}]; context.files=['c'];
        context.enabledByConfig=enabled;context.generation=generation;
        context.completeScan(code);
    }
    assert.equal(requests.length,1);
    assert.equal(scheduled.length,4);
});

test('scheduler is owned by wallpaper engine and settings are translated and opt-in', () => {
    assert.match(read('src/quickshell/wallpaper/WallpaperEngine.qml'), /WallpaperCarousel \{\}/);
    assert.match(read('src/quickshell/Shell.qml'), /active: !performanceMode\s+sourceComponent: WallpaperEngine/);
    assert.match(qml, /Config.dataReady && Config.getSetting\("wallpaperCarousel.enabled", false\) === true/);
    assert.match(qml, /Wallpaper.requestWallpaper\(output, choice.path, "fade"\)/);
    const guide = read('src/quickshell/guide/theme/ThemeTab.qml');
    const nix = read('nix/settings-options.nix');
    for (const key of ['enabled','interval','includeVideos']) {
        assert.ok(guide.includes(`Config.setSetting("wallpaperCarousel.${key}"`));
        assert.match(nix, new RegExp(`${key} = mkOpt`));
    }
    for (const lang of ['en','pt']) {
        const labels=JSON.parse(read(`src/assets/languages/${lang}.json`)).guide.theme.wallpaper;
        for(const k of ['title','desc','interval','interval_desc','videos','videos_desc']) assert.ok(labels['carousel_'+k]);
    }
});
