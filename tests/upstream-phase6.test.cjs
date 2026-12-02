const {test} = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const vm = require('node:vm');
const {spawnSync} = require('node:child_process');
const repo = path.join(__dirname, '..');
const source = fs.readFileSync(path.join(repo, 'src/quickshell/singletons/theme/Matugen.qml'), 'utf8');
const script = path.join(repo, 'src/scripts/wallpaper/matugen_generate.sh');
const template = path.join(repo, 'src/assets/matugen/templates/serpantinum_matugen_colors.json.template');
function context(names, props) {
    const c = vm.createContext(props);
    c.root = c;
    for (const name of names) {
        const start = source.indexOf('\n    function ' + name + '(');
        assert.notEqual(start, -1, name);
        const end = source.indexOf('\n    }', start);
        vm.runInContext(source.slice(start, end + 6), c);
    }
    return c;
}
function fixture(t) {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'theme-test-'));
    t.after(() => fs.rmSync(dir, {recursive: true, force: true}));
    const state = path.join(dir, 'state with spaces');
    const palette = path.join(dir, "color's", 'palette.json');
    const config = path.join(dir, "user's config", 'config.toml');
    fs.mkdirSync(path.dirname(config), {recursive: true});
    const bin = path.join(dir, 'bin'); fs.mkdirSync(bin);
    const log = path.join(dir, 'log');
    // Mock the Matugen executable, not the generator script.
    fs.writeFileSync(path.join(bin, 'matugen'), `#!/usr/bin/env python3
import os,sys,json,tomllib,pathlib
args=sys.argv[1:]
config=pathlib.Path(args[args.index('-c')+1])
with open(os.environ['LOG'],'a') as f: f.write(json.dumps({'args':args,'cwd':os.getcwd()})+'\\n')
if os.environ.get('FAIL')=='1': sys.exit(7)
if os.environ.get('NO_WRITE')=='1': sys.exit(0)
if 'image' in args:
    data=tomllib.loads(config.read_text())
    pathlib.Path(data['templates']['quickshell']['output_path']).write_text(os.environ.get('PALETTE_CONTENT', '{"base":"#123456"}'))
`, {mode:0o755});
    const run = (kind,args,env={}) => spawnSync('bash',[script,kind,state,palette,config,template,...args],{encoding:'utf8',env:{...process.env,PATH:bin+':'+process.env.PATH,LOG:log,...env}});
    return {dir,state,palette,config,log,run};
}
test('latest image request supersedes a queued request even when already running', () => {
    const c=context(['generate'],{isMatugenTheme:()=>true,Config:{getSetting:()=>({})},isRunning:true,_currentReqType:'image',_currentImagePath:'/a.png',_currentMode:'dark',_currentSchemeType:'scheme-smart'});
    assert.equal(c.generate('/b.png'),false);
    assert.equal(c._pendingRequest.imagePath,'/b.png');
    assert.equal(c.generate('/a.png'),true);
    assert.equal(c._pendingRequest,null);
});
test('latest static request cancels queued image request',()=>{
    const colors={base:'#123456'};
    const c=context(['generateFromStatic'],{Config:{getSetting:()=>({})},isRunning:true,_currentReqType:'static',_currentStaticJson:JSON.stringify(colors),_currentMode:'dark',_pendingRequest:{type:'image'}});
    assert.equal(c.generateFromStatic(colors),true);assert.equal(c._pendingRequest,null);
});
test('synthetic palettes contain upstream fixed and contrast roles',()=>{
    const c=context(['toMd3'],{});
    const md3=c.toMd3({blue:'#abcdef',green:'#234567',peach:'#fedcba',yellow:'#ffeedd',teal:'#223344'}).colors;
    for(const role of ['primary','secondary','tertiary']) {
        assert.ok(md3[role+'_fixed_dim'].default.hex);
        assert.ok(md3['on_'+role+'_fixed_variant'].default.hex);
    }
    assert.equal(md3.secondary_fixed_dim.default.hex,'#234567');
});
test('image fallback renders only the shell palette and publishes its cache before exit',t=>{
    const f=fixture(t);const image=path.join(f.dir,"image's ; file.png");
    const r=f.run('image',[image,'dark','scheme-smart']);assert.equal(r.status,0,r.stderr);
    assert.equal(fs.readFileSync(f.palette,'utf8'),'{"base":"#123456"}\n');
    assert.equal(fs.readFileSync(path.join(f.state,'qs_matugen_colors.json'),'utf8'),fs.readFileSync(f.palette,'utf8'));
    const logged=JSON.parse(fs.readFileSync(f.log,'utf8'));assert.equal(logged.args[1],image);
    assert.deepEqual(fs.readdirSync(f.state),['qs_matugen_colors.json']);
});
test('external config takes precedence and retains relative template working directory',t=>{
    const f=fixture(t);fs.writeFileSync(f.config,`[templates.quickshell]\noutput_path = ${JSON.stringify(f.palette)}\n`);
    const r=f.run('image',['/tmp/a.png','light','scheme-tonal-spot']);assert.equal(r.status,0,r.stderr);
    const logged=JSON.parse(fs.readFileSync(f.log,'utf8'));assert.equal(logged.cwd,path.dirname(f.config));assert.equal(logged.args[3],f.config);
});
test('static theme without external templates needs no Matugen invocation',t=>{
    const f=fixture(t);const r=f.run('static',['{"base":"#abcdef"}','{"colors":{}}']);assert.equal(r.status,0,r.stderr);
    assert.equal(fs.existsSync(f.log),false);assert.deepEqual(JSON.parse(fs.readFileSync(f.palette)),{base:'#abcdef'});
});
test('failed fallback generation preserves prior palette and cache',t=>{
    const f=fixture(t);assert.equal(f.run('image',['/a.png','dark','scheme-smart']).status,0);
    const before=fs.readFileSync(f.palette,'utf8');assert.equal(f.run('image',['/b.png','light','scheme-smart'],{FAIL:'1'}).status,7);
    assert.equal(fs.readFileSync(f.palette,'utf8'),before);assert.deepEqual(fs.readdirSync(f.state),['qs_matugen_colors.json']);
});

test('external success without writing does not republish stale colors',t=>{
    const f=fixture(t);assert.equal(f.run('image',['/a.png','dark','scheme-smart']).status,0);
    fs.writeFileSync(f.config,`[templates.quickshell]\noutput_path = ${JSON.stringify(f.palette)}\n`);
    const cache=path.join(f.state,'qs_matugen_colors.json');const before=fs.readFileSync(cache,'utf8');
    const r=f.run('image',['/b.png','dark','scheme-smart'],{NO_WRITE:'1'});
    assert.notEqual(r.status,0);assert.match(r.stderr,/did not update/);assert.equal(fs.readFileSync(cache,'utf8'),before);
    assert.equal(f.run('image',['/b.png','dark','scheme-smart']).status,0);
});
test('malformed external palette does not replace the last valid cache',t=>{
    const f=fixture(t);assert.equal(f.run('image',['/a.png','dark','scheme-smart']).status,0);
    fs.writeFileSync(f.config,`[templates.quickshell]\noutput_path = ${JSON.stringify(f.palette)}\n`);
    const cache=path.join(f.state,'qs_matugen_colors.json');const before=fs.readFileSync(cache,'utf8');
    for (const invalid of ['not json','[]','{"unrelated":true}','{"base":"garbage"}']) {
        assert.notEqual(f.run('image',['/b.png','dark','scheme-smart'],{PALETTE_CONTENT:invalid}).status,0);
        assert.equal(fs.readFileSync(cache,'utf8'),before);
    }
});
test('invalid static palette does not replace the existing palette',t=>{
    const f=fixture(t);assert.equal(f.run('static',['{"base":"#abcdef"}','{}']).status,0);
    assert.notEqual(f.run('static',['{"base":"garbage"}','{}']).status,0);
    assert.deepEqual(JSON.parse(fs.readFileSync(f.palette)),{base:'#abcdef'});
});
