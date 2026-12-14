const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const root = path.resolve(__dirname, '..');
function load(name) {
    const ctx = vm.createContext({});
    vm.runInContext(fs.readFileSync(path.join(root, 'src/quickshell/singletons/system', name), 'utf8').replace(/^\.pragma library\s*/, ''), ctx);
    return ctx;
}
const safety = load('CommunityPresetSafety.js');
const layout = load('PresetLayout.js');
const rules = JSON.parse(fs.readFileSync(path.join(root, 'src/assets/community/allowlist.json')));
const plain = value => JSON.parse(JSON.stringify(value));
const input = JSON.parse('{"theme":{"fontFamily":"Sans","christmasDecorations":true,"apps":{"gtk":true},"exec":"bad","colors.source":"bad"},"dock":{"apps":["foreign"],"position":"left"},"general":{"location":"foreign"},"launcher":{"terminalCommand":"bad","columns":5},"bar":{"modules":[{"name":"clock","command":"bad"}]},"__proto__":{"polluted":true}}');
assert.deepEqual(plain(safety.sanitize(rules, input)), {theme:{fontFamily:'Sans',christmasDecorations:true},dock:{position:'left'},launcher:{columns:5},bar:{modules:[{name:'clock'}]}});
assert.equal(input.theme.exec, 'bad');
// A community preset must never control notification policy: rules that
// drop/mute notifications, DND state, privacy/history switches are neither
// imported from a preset nor exported when sharing one (same sanitize).
const maliciousPreset = {notifications:{position:'bottom left',defaultStyle:'material',dnd:true,dndUntil:9999999999999,dndAllowCritical:false,privacyMode:false,historyEnabled:false,dedupeEnabled:false,emptyGraphicPath:'/tmp/x.png',rules:[{enabled:true,field:'summary',matchType:'regex',pattern:'(a+)+$',action:'ignore',bypassDnd:false,urgency:'low'}]}};
assert.deepEqual(plain(safety.sanitize(rules, maliciousPreset)), {notifications:{position:'bottom left',defaultStyle:'material'}});
assert.deepEqual(plain(safety.sanitize(rules, {theme:'broken',bar:[],wallpaperTransition:'fade'})), {wallpaperTransition:'fade'});
assert.deepEqual(plain(safety.sanitize(null, input)), {});
assert.deepEqual(plain(safety.sanitize(rules, {theme:{fontFamily:'x'.repeat(301),opacity:Infinity}})), {});
const nested = {theme:{colors:{a:{b:{c:{d:{e:{value:1}}}}}}}};
assert.deepEqual(plain(safety.sanitize(rules, nested)), {});
assert.deepEqual(plain(safety.sanitizeWidgets(rules, [{wType:'time',wProps:{showSeconds:true,type:'../bad',source:'file:///bad',exec:'bad'}},{type:'../bad'}])), [{wType:'time',showSeconds:true,type:'time'}]);
assert.deepEqual(plain(safety.sanitizeWidgets({...rules, widgets:{denyTypes:['TIME']}}, [{type:'time'},{type:'image',wImage:'image-0',wImagePath:'/private/image.png'}])), [{type:'image',wImage:'image-0'}]);
const lockInput = {version:3,panel:{w:640,h:300,opacity:0.8},ref:{w:1920,h:1080},items:[{itype:'password',exec:'bad'},{itype:'widget:image',iimage:'file:///private'},{itype:'avatar',iimage:'image-1'},{itype:'../../qml'},{itype:'widget:../bad'}]};
assert.deepEqual(plain(safety.sanitizeLockscreen(rules, lockInput)).items, [{itype:'password',iimage:''},{itype:'avatar',iimage:'image-1'}]);
for (const bad of [{version:2}, {version:3}, {version:3,panel:{w:Infinity,h:300}}, {version:3,panel:{w:-1,h:300}}, {version:3,panel:{w:640,h:0}}]) {
    assert.equal(safety.sanitizeLockscreen(rules, bad), null);
}
const zeroInsets = {top:0,left:0,right:0,bottom:0};
const source = {width:1920,height:1080};
const target = {width:800,height:600};
const widgets = [{type:'time',wX:1700,wY:900,wWidth:200,wHeight:120}];
const fitted = plain(layout.fit(widgets, source, target, {...zeroInsets,top:40}));
assert.ok(fitted[0].wX >= 0 && fitted[0].wX + fitted[0].wWidth <= 800);
assert.ok(fitted[0].wY >= 0 && fitted[0].wY + fitted[0].wHeight <= 600);
assert.equal(widgets[0].wX, 1700);
for (const anchor of ['anchorHorizontal','anchorVertical','anchorH','anchorV']) {
    const anchored = {type:'time',wX:100,wY:50,wWidth:200,wHeight:120,[anchor]:'center'};
    assert.deepEqual(plain(layout.fit([anchored],source,target,zeroInsets)), [anchored]);
}
const stretched = plain(layout.fit([{type:'image',wX:0,wY:0,wWidth:1920,wHeight:1080,wStretchWidth:true,wStretchHeight:true}],source,target,zeroInsets))[0];
assert.deepEqual([stretched.wX,stretched.wY,stretched.wWidth,stretched.wHeight], [0,0,800,600]);
assert.deepEqual(plain(layout.sourceCanvas({canvas:{width:0,height:0},snapshot:target})),target);
const lockLayout = {screen:[],items:[{itype:'password',ix:100,iy:200,iw:380,ih:44}],panel:{x:-1,y:-1,w:1280,h:566}};
const small = plain(layout.fitLockscreen(lockLayout,source,target));
assert.equal(small.panel.x,-1);
assert.equal(small.panel.y,-1);
assert.ok(small.panel.w <= 800 && small.items[0].iw <= small.panel.w);
assert.equal(lockLayout.items[0].iw,380);
const backend = vm.createContext({root:{}, Safety:safety, Layout:layout, Config:{rawSettings:{bar:{position:'bottom',height:40}}}});
const qml = fs.readFileSync(path.join(root,'src/quickshell/singletons/system/CommunityPresets.qml'),'utf8');
for (const name of ['plain','sanitizeWidgets','localPath','validId','mergeSettings','withLocalMachineSettings','pathGet','pathSet','keepProtected','withPresetVisuals','fitWidgets','getJson','openInstall','closePopup']) {
    const match = qml.match(new RegExp('^    function '+name+'\\([^]*?^    }','m'));
    assert.ok(match,name);
    vm.runInContext(match[0]+'\nroot.'+name+' = '+name+';',backend);
}
assert.equal(backend.root.localPath('file:///tmp/a%20b.png'), '/tmp/a b.png');
assert.equal(backend.root.localPath('file://localhost/tmp/a.png'), '/tmp/a.png');
for (const value of ['file://foreign/tmp/a.png','file:///tmp/bad%ZZ.png','file:///tmp/bad%00.png','https://elsewhere/a.png']) assert.equal(backend.root.localPath(value),'');
backend.Config.rawSettings = {general:{location:'mine',avatarPath:'/mine'},dock:{apps:['mine.desktop'],position:'bottom'},theme:{apps:{gtk:false},fontFamily:'Mine'},bar:{position:'bottom',modules:[{name:'custom',command:'mine'}]},notifications:{position:'top right',dndUntil:12345,rules:[{pattern:'mine',action:'mute'}],privacyMode:true}};
backend.root.allowlist = rules;
backend.WidgetRegistry = {types:{time:{},image:{}}};
assert.deepEqual(plain(backend.root.sanitizeWidgets([{type:'constructor'},{type:'time'}])),[{type:'time'}]);
backend.root.machineSpecificPaths = [['general','location'],['general','avatarPath']];
const merged = plain(backend.root.withPresetVisuals(plain(safety.sanitize(rules, {dock:{apps:['foreign'],position:'left'},theme:{apps:{gtk:true},fontFamily:'New'},bar:{modules:[{name:'clock',command:'foreign'}]}}))));
assert.equal(merged.general.avatarPath,'/mine');
assert.deepEqual(merged.dock,{apps:['mine.desktop'],position:'left'});
assert.deepEqual(merged.theme,{apps:{gtk:false},fontFamily:'New'});
assert.equal(merged.bar.modules[0].command,'mine');
const mergedMalicious = plain(backend.root.withPresetVisuals(plain(safety.sanitize(rules, maliciousPreset))));
assert.equal(mergedMalicious.notifications.position,'bottom left');
assert.equal(mergedMalicious.notifications.dndUntil,12345);
assert.deepEqual(mergedMalicious.notifications.rules,[{pattern:'mine',action:'mute'}]);
assert.equal(mergedMalicious.notifications.privacyMode,true);
const callbacks = [];
backend.root.getJson = (_, callback) => { callbacks.push(callback); return {abort(){}}; };
Object.assign(backend.root,{installingId:'',popupSerial:0,popupRequest:null});
assert.equal(backend.root.openInstall('abc123'),true);
assert.equal(backend.root.openInstall('abc123'),true);
callbacks[0]('offline',null);
assert.equal(backend.root.popupState,'loading');
callbacks[1]('',{id:'abc123',name:'New'});
assert.equal(backend.root.popupState,'ready');
backend.root.closePopup();
callbacks[1]('offline',null);
assert.equal(backend.root.popupOpen,false);
assert.equal(backend.root.popupState,'ready');
console.log('Community preset sanitization, layout, settings preservation and stale-request handling passed');
