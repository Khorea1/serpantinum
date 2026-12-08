const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const vm = require('node:vm');
const {spawnSync} = require('node:child_process');
const repo = path.join(__dirname, '..');
const themeDir = path.join(repo, 'src/quickshell/singletons/theme');
const script = path.join(repo, 'src/scripts/wallpaper/wallpaper_state.py');
const plain = value => JSON.parse(JSON.stringify(value));
const Queue = vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(themeDir, 'WallpaperQueue.js'), 'utf8'), Queue);
function context(file, methods, props) {
    const source = fs.readFileSync(path.join(themeDir, file), 'utf8');
    const c = vm.createContext(props); c.root = c;
    for (const name of methods) {
        const start = source.indexOf('\n    function ' + name + '(');
        assert.notEqual(start, -1, name);
        const end = source.indexOf('\n    }', start);
        vm.runInContext(source.slice(start, end + 6), c);
    }
    return c;
}
function fixture(t) {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'wallpaper-test-'));
    t.after(() => fs.rmSync(dir, {recursive:true, force:true}));
    const cache = path.join(dir, "cache's space");
    const image = path.join(dir, "image's ; $(touch nope).png");
    fs.writeFileSync(image, 'image data');
    const bin = path.join(dir, 'bin'); fs.mkdirSync(bin);
    const log = path.join(dir, 'log');
    fs.writeFileSync(path.join(bin, 'awww'), `#!/usr/bin/env python3
import os,sys,json
with open(os.environ['LOG'],'a') as f: f.write(json.dumps(sys.argv[1:])+'\\n')
sys.exit(int(os.environ.get('FAIL','0')))
`, {mode:0o755});
    const run = (action, output, args=[], env={}) => spawnSync('python3',[script,action,cache,output,...args],{encoding:'utf8',env:{...process.env,PATH:bin+':'+process.env.PATH,LOG:log,...env}});
    return {cache,image,bin,log,run,dir};
}
test('queue replaces only the matching output and resolves actual screens', () => {
    const a = {output:'DP-1',path:'a'}, b = {output:'DP-2',path:'b'}, c = {output:'DP-1',action:'clear'};
    assert.deepEqual(plain(Queue.enqueue([a,b],c)), [b,c]);
    assert.deepEqual(plain(Queue.targetNames([{name:'DP-1'},{name:'DP-2'}],'all')), ['DP-1','DP-2']);
    assert.deepEqual(plain(Queue.targetNames([{name:'DP-1'}],'missing')), []);
});
test('awww success uses literal argv and publishes compatible cache files', t => {
    const f = fixture(t);
    const r=f.run('apply','DP-1',['--backend=awww','--path='+f.image,'--transition=wipe']);
    assert.equal(r.status,0,r.stderr);
    assert.equal(JSON.parse(r.stdout).external,true);
    assert.deepEqual(JSON.parse(fs.readFileSync(f.log,'utf8')),['img','--outputs','DP-1','--transition-type','wipe','--transition-duration','1',f.image]);
    assert.equal(fs.readFileSync(path.join(f.cache,'current_DP-1'),'utf8'),f.image);
    assert.equal(fs.readFileSync(path.join(f.cache,'current_wallpaper_DP-1.png'),'utf8'),'image data');
    assert.equal(fs.readFileSync(path.join(f.cache,'history.txt'),'utf8'),path.basename(f.image)+'\n');
});
test('awww failure and missing executable fall back to QML without losing state', t => {
    const f=fixture(t);
    let r=f.run('apply','DP-1',['--backend=awww','--path='+f.image],{FAIL:'7'});
    assert.equal(r.status,0,r.stderr);assert.equal(JSON.parse(r.stdout).external,false);
    fs.unlinkSync(path.join(f.bin,'awww'));
    // A restricted PATH excludes any installed awww but includes the Python interpreter.
    fs.symlinkSync('/usr/bin/python3',path.join(f.bin,'python3'));
    r=f.run('restore','DP-1',['--backend=awww','--path='+f.image],{PATH:f.bin});
    assert.equal(r.status,0,r.stderr);assert.equal(JSON.parse(r.stdout).external,false);
    assert.equal(JSON.parse(f.run('read','DP-1').stdout).path,f.image);
});
test('restore does not duplicate history; clear only removes the selected output',t=>{
    const f=fixture(t);
    for(const output of ['DP-1','DP-2']) assert.equal(f.run('apply',output,['--path='+f.image]).status,0);
    assert.equal(f.run('restore','DP-1',['--path='+f.image]).status,0);
    assert.equal(fs.readFileSync(path.join(f.cache,'history.txt'),'utf8'),path.basename(f.image)+'\n');
    assert.equal(f.run('clear','DP-1').status,0);
    assert.equal(JSON.parse(f.run('read','DP-1').stdout).path,'');
    assert.equal(JSON.parse(f.run('read','DP-2').stdout).path,f.image);
    assert.equal(fs.existsSync(path.join(f.cache,'current_wallpaper_DP-2.png')),true);
});
test('invalid path and output leave existing saved wallpaper untouched',t=>{
    const f=fixture(t);assert.equal(f.run('apply','DP-1',['--path='+f.image]).status,0);
    assert.notEqual(f.run('apply','DP-1',['--path='+f.image+'missing']).status,0);
    assert.notEqual(f.run('apply','../outside',['--path='+f.image]).status,0);
    assert.equal(JSON.parse(f.run('read','DP-1').stdout).path,f.image);
});
test('video snapshot uses QML and completes before publication',t=>{
    const f=fixture(t);
    const video=path.join(f.dir,'movie.mp4');fs.writeFileSync(video,'video');
    fs.writeFileSync(path.join(f.bin,'ffmpeg'),'#!/bin/sh\nfor arg do output=$arg; done\nprintf snapshot > "$output"\n',{mode:0o755});
    const r=f.run('apply','DP-1',['--path='+video,'--backend=awww']);
    assert.equal(r.status,0,r.stderr);const result=JSON.parse(r.stdout);
    assert.equal(result.external,false);assert.equal(result.video,true);assert.equal(result.snapshot,true);
    assert.equal(fs.existsSync(f.log),false);
    assert.equal(fs.readFileSync(path.join(f.cache,'current_wallpaper_DP-1.png'),'utf8'),'snapshot');
    assert.equal(fs.readFileSync(path.join(f.cache,'current_wallpaper.png'),'utf8'),'snapshot');
});
test('QML publication hides its surface only on confirmed external success',()=>{
    const calls=[];
    const c=context('Wallpaper.qml',['publish'],{Queue,Quickshell:{screens:[{name:'DP-1'}]},backend:'awww',screenWallpapers:{},screenWallpaperPaths:{},screenAwwwActive:{},wallpaperApplied:(...a)=>calls.push(a),wallpaperChanged:()=>{},wallpaperCleared:()=>{},Matugen:{generate:()=>{}}});
    const req={action:'apply',output:'DP-1',transition:'fade'};
    c.publish(req,{name:'a',path:'/a',external:false,video:false});assert.equal(c.screenAwwwActive['DP-1'],false);
    c.publish(req,{name:'b',path:'/b',external:true,video:false});assert.equal(c.screenAwwwActive['DP-1'],true);
    c.backend='qml';c.publish(req,{name:'b',path:'/b',external:true,video:false});assert.equal(c.screenAwwwActive['DP-1'],false);
    c.publish({action:'clear',output:'DP-1'},{});assert.equal(c.screenWallpaperPaths['DP-1'],undefined);
    assert.equal(calls.length,3);
});
test('stale restore after clear is ignored; a recreated engine receives current state',()=>{
    const requests=[],events=[];
    const c=context('Wallpaper.qml',['revisionFor','restoreWallpaper'],{activeRequest:null,pending:[],requestRevisions:{'DP-1':2},screenWallpaperPaths:{},screenWallpapers:{},screenAwwwActive:{},backend:'qml',enqueue:r=>requests.push(r),wallpaperApplied:(...a)=>events.push(a)});
    c.restoreWallpaper('DP-1','/stale',1);assert.equal(requests.length,0);
    c.restoreWallpaper('DP-1','/valid',2);assert.equal(requests.length,1);
    c.screenWallpaperPaths={'DP-1':'/new'};c.screenWallpapers={'DP-1':'new'};
    c.restoreWallpaper('DP-1','/stale',1);assert.equal(events[0][1],'/new');
});
test('updated snapshot forces regeneration even when Matugen is already using the same path',()=>{
    const c=context('Matugen.qml',['generate'],{isMatugenTheme:()=>true,Config:{getSetting:()=>({})},isRunning:true,_currentReqType:'image',_currentImagePath:'/snapshot.png',_currentMode:'dark',_currentSchemeType:'scheme-smart'});
    assert.equal(c.generate('/snapshot.png',undefined,undefined,true),false);
    assert.equal(c._pendingRequest.force,true);
    assert.equal(c._pendingRequest.imagePath,'/snapshot.png');
});
