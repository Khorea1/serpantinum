import functools
import hashlib
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
import json
import os
from pathlib import Path
import re
import select
import shutil
import stat
import subprocess
import tempfile
import threading
import zipfile
from urllib.error import HTTPError
from urllib.request import Request, urlopen

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'src/quickshell/singletons/system/CommunityPresets.qml'


def embedded(name):
    source = SOURCE.read_text()
    match = re.search(r'readonly property string ' + name + r': ("(?:[^"\\]|\\.)*")((?:\n\s*\+ "(?:[^"\\]|\\.)*")*)', source)
    assert match, name
    return ''.join(json.loads(value) for value in re.findall(r'"(?:[^"\\]|\\.)*"', match.group()))


def run(args, **kwargs):
    return subprocess.run(args, capture_output=True, text=True, timeout=8, **kwargs)


def archive(path, doc, files=None):
    with zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED) as z:
        z.writestr('preset.json', json.dumps(doc))
        for name, value in (files or {}).items():
            z.writestr(name, value)


def exercise_backend(root):
    wall = root / 'wallpaper.jpg'
    image = root / 'image.png'
    subprocess.run(['magick', '-size', '16x12', 'xc:#234567', str(wall)], check=True, timeout=3)
    subprocess.run(['magick', '-size', '8x8', 'xc:#876543', str(image)], check=True, timeout=3)
    doc = {'kind': 'serpantinum-preset', 'format': 1, 'name': 'A setup', 'settings': {'theme': {'fontFamily': 'Sans'}}, 'widgets': [{'type': 'image', 'wImage': 'image-0', 'wImagePath': '/private/leak.png'}], 'snapshot': {'width': 800, 'height': 600}, 'lockscreen': {'version': 3, 'ref': {'w': 800, 'h': 600}, 'panel': {'w': 600, 'h': 300}, 'screen': [], 'items': [{'itype': 'password'}, {'itype': 'avatar', 'iimage': 'image-0'}]}}
    bundle = root / 'setup.serp.zip'
    archive(bundle, doc, {'wallpaper.jpg': wall.read_bytes(), 'images/image-0.png': image.read_bytes()})
    extract = embedded('extractScript')
    def unpack(path):
        return run(['python3', '-I', '-c', extract, str(path), str(root / 'extract')])
    result = unpack(bundle)
    assert result.returncode == 0, result.stderr
    extracted = json.loads(result.stdout)
    assert extracted['doc']['lockscreen']['items'][0]['itype'] == 'password'
    assert Path(extracted['dir'], 'wallpaper.jpg').exists()
    invalid = root / 'invalid.serp.zip'
    for name, value in [('../escaped', b'bad'), ('wallpaper.png', b'<svg xmlns="http://www.w3.org/2000/svg"/>'), ('wallpaper.mp4', b'#EXTM3U\nfile:///private/video\n'), ('fonts/font.ttf', b'not a font'), ('images/image-0.png', b'x' * (3 * 1024 * 1024 + 1)), ('preset.json', b'x' * (1024 * 1024 + 1))]:
        if name == 'preset.json':
            with zipfile.ZipFile(invalid, 'w') as z:
                z.writestr(name, value)
        else:
            archive(invalid, doc, {name: value})
        assert unpack(invalid).returncode != 0, name
        assert not (root / 'escaped').exists()
    with zipfile.ZipFile(invalid, 'w') as z:
        z.writestr('preset.json', json.dumps(doc))
        link = zipfile.ZipInfo('images/image-0.png')
        link.create_system = 3
        link.external_attr = (stat.S_IFLNK | 0o777) << 16
        z.writestr(link, '/etc/passwd')
    assert unpack(invalid).returncode != 0
    for bad_doc in [dict(doc, format=True), dict(doc, settings={'opacity': float('nan')})]:
        archive(invalid, bad_doc)
        assert unpack(invalid).returncode != 0
    result = unpack(bundle)
    assert result.returncode == 0, result.stderr
    extracted = json.loads(result.stdout)
    installed = root / 'installed'
    local = run(['bash', '-c', embedded('installFileScript'), '_', extracted['dir'], str(installed), 'wallpaper.jpg', str(root / 'walls/copy.jpg'), '320', '240', '#112233', json.dumps(doc), 'image-0 images/image-0.png', str(root / 'images'), extracted['id'], '', str(root / 'fonts')])
    assert local.returncode == 0, local.stderr
    assert (installed / 'preview.jpg').exists()
    assert (root / 'walls/copy.jpg').exists()
    assert (root / 'images' / (extracted['id'] + '-image-0.png')).exists()
    web = root / 'web'
    web.mkdir()
    for name in ('preview.jpg', 'wallpaper.jpg'):
        shutil.copyfile(wall, web / name)
    remote = dict(doc, id='abc123', images={})
    (web / 'preset.json').write_text(json.dumps(remote))
    class Handler(SimpleHTTPRequestHandler):
        def log_message(self, *args):
            pass
    server = ThreadingHTTPServer(('127.0.0.1', 0), functools.partial(Handler, directory=str(web)))
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    try:
        url = 'http://127.0.0.1:' + str(server.server_port)
        destination = root / 'remote'
        args = ['bash', '-c', embedded('installScript'), '_', str(destination), 'abc123', url + '/preset.json', url + '/preview.jpg', url + '/wallpaper.jpg', hashlib.sha256(wall.read_bytes()).hexdigest(), '=http,https', str(root / 'walls/remote.jpg'), str(root / 'images'), '', '', '', str(root / 'fonts')]
        result = run(args)
        assert result.returncode == 0, result.stderr
        previous = (destination / 'preset.json').read_bytes()
        args[9] = '0' * 64
        assert run(args).returncode != 0
        assert (destination / 'preset.json').read_bytes() == previous
        args[9] = hashlib.sha256(wall.read_bytes()).hexdigest()
        remote['images'] = {'../../escape': {'file': '../bad.png', 'sha256': '0' * 64}}
        (web / 'preset.json').write_text(json.dumps(remote))
        assert run(args).returncode != 0
        assert (destination / 'preset.json').read_bytes() == previous
        assert not Path(str(destination) + '.part').exists()
        remote['images'] = {}
        for payload in (json.dumps(remote) + '\n' + json.dumps(remote), json.dumps(dict(remote, id='wrong123'))):
            (web / 'preset.json').write_text(payload)
            assert run(args).returncode != 0
            assert (destination / 'preset.json').read_bytes() == previous
        remote['images'] = {'image-0': {'file': 'image-0.png', 'sha256': hashlib.sha256(image.read_bytes()).hexdigest()}}
        shutil.copyfile(image, web / 'image-0.png')
        (web / 'preset.json').write_text(json.dumps(remote))
        assert run(args).returncode == 0
        assert (root / 'images/abc123-image-0.png').read_bytes() == image.read_bytes()
        assert json.loads((destination / 'preset.json').read_text())['wallpaper']['file'] == 'wallpaper.jpg'
    finally:
        server.shutdown()
        server.server_close()
    env = os.environ.copy()
    env.update(HOME=str(root), XDG_DOWNLOAD_DIR=str(root / 'downloads'))
    exported = run(['python3', '-I', '-c', embedded('bundleScript'), 'setup', json.dumps(doc), json.dumps({'images/image-0.png': str(image)}), str(wall), '', '', ''], env=env)
    assert exported.returncode == 0, exported.stderr
    roundtrip = unpack(exported.stdout.strip())
    assert roundtrip.returncode == 0, roundtrip.stderr
    assert json.loads(roundtrip.stdout)['doc']['lockscreen'] == doc['lockscreen']
    return bundle


SHELL = '''import QtQuick
import Quickshell
import Quickshell.Io
import "./"

ShellRoot {
    id: root
    property int phase: 0
    property int attempts: 0
    property QtObject lockSink: QtObject {
        property real screenW: 800
        property real screenH: 600
        property var data: null
        property int saves: 0
        property var reference: null
        function applyData(value) { data = value; return true; }
        function setReference(w,h) { reference = [w,h]; }
        function saveNow() { saves++; }
    }
    function check(ok, label) { if (!ok) { console.log("PRESET_FAIL", label); Qt.quit(); } }
    Process {
        id: exportProbe
        command: ["test", "-f", Quickshell.env("XDG_DOWNLOAD_DIR") + "/Runtime_setup.serp.zip"]
        onExited: function(code) {
            if (code === 0) { console.log("PRESET_RUNTIME_OK"); Qt.quit(); }
        }
    }
    Timer {
        interval: 100; repeat: true; running: true
        onTriggered: {
            if (++root.attempts > 55) { console.log("PRESET_FAIL timeout", root.phase, CommunityPresets.lastError); Qt.quit(); return; }
            if (!CommunityPresets.ready || !Config.dataReady) return;
            if (root.phase === 0) {
                root.check(!CommunityPresets.applyLockscreen({version:3,panel:{w:600,h:300}}), "no optional lock backend");
                CommunityPresets.lockscreenBackend = root.lockSink;
                root.check(!CommunityPresets.applyLockscreen({version:3,panel:{w:-1,h:300}}), "invalid lock rejected");
                root.check(root.lockSink.data === null, "invalid lock did not mutate backend");
                Config.updateJsonBulk({general:{avatarPath:"/personal/avatar",location:"personal"},dock:{apps:["personal.desktop"],position:"bottom"},theme:{apps:{gtk:false},christmasDecorations:true},bar:{monitors:["personal"],modules:[{name:"custom",command:"personal-cmd"}]}});
                let visual = CommunityPresets.withPresetVisuals(CommunityPresets.sanitize({general:{avatarPath:"foreign"},dock:{apps:["foreign.desktop"],position:"left"},theme:{apps:{gtk:true},fontFamily:"Sans"},bar:{modules:[{name:"clock",command:"foreign-cmd"}]}}));
                root.check(visual.general.avatarPath === "/personal/avatar" && visual.general.location === "personal", "machine settings");
                root.check(visual.dock.apps[0] === "personal.desktop" && visual.dock.position === "left", "dock preferences");
                root.check(visual.theme.apps.gtk === false && visual.theme.christmasDecorations === true, "personal theme choices");
                root.check(visual.bar.modules[0].command === "personal-cmd", "local commands");
                CommunityPresets.popupFile = JSON.parse(Quickshell.env("PRESET_TEST_FILE"));
                root.check(CommunityPresets.installLocal(true), "install and apply local bundle");
                root.phase = 1;
            } else if (root.phase === 1 && CommunityPresets.installingId === "" && root.lockSink.saves > 0) {
                root.check(CommunityPresets.installed.length === 1, "installed preset discovered");
                root.check(Config.getSetting("dock",{}).apps[0] === "personal.desktop", "apply preserves personal apps");
                root.check(Config.getSetting("theme",{}).fontFamily === "Sans", "visual settings applied");
                root.check(Config.getSetting("bar",{}).modules && Config.getSetting("bar",{}).modules[0].command === "personal-cmd", "apply preserves local commands " + JSON.stringify(Config.rawSettings));
                root.check(root.lockSink.data.items[0].itype === "password", "validated lock applied");
                root.check(root.lockSink.data.items[1].iimage.indexOf(Caching.stateDir + "/widget-images/") === 0, "lock image resolved to managed asset");
                root.check(root.lockSink.reference[0] === 800, "lock reference updated");
                let saves = root.lockSink.saves;
                root.check(CommunityPresets.apply({id:"abc123",settings:{}}), "apply preset without lock");
                root.check(root.lockSink.saves === saves, "preset without lock preserves personal lock");
                CommunityPresets.shareBundle({id:"saved123",name:"Runtime setup",settings:CommunityPresets.plain(Config.rawSettings),widgets:{test:[{type:"image",wImagePath:root.lockSink.data.items[1].iimage}]},wallpapers:{},lockscreen:root.lockSink.data,snapshot:{screen:"test",width:800,height:600}}, "", null, false);
                root.phase = 2;
            } else if (root.phase === 2 && !exportProbe.running) {
                exportProbe.running = true;
            }
        }
    }
}
'''


def exercise_runtime(root, bundle):
    project = root / 'src/quickshell'
    shutil.copytree(ROOT / 'src/quickshell', project)
    assets = root / 'src/assets'
    assets.mkdir()
    shutil.copytree(ROOT / 'src/assets/community', assets / 'community')
    shutil.copytree(ROOT / 'src/assets/languages', assets / 'languages')
    with zipfile.ZipFile(bundle) as z:
        doc = json.loads(z.read('preset.json'))
        doc['snapshot'] = {'width': 100, 'height': 16384}
        files = {'wallpaper.jpg': z.read('wallpaper.jpg'), 'images/image-0.png': z.read('images/image-0.png')}
    portrait = root / 'portrait.serp.zip'
    archive(portrait, doc, files)
    fixture = run(['python3', '-I', '-c', embedded('extractScript'), str(portrait), str(root / 'fixture')])
    assert fixture.returncode == 0, fixture.stderr
    registry = project / 'qmldir'
    text = registry.read_text()
    for line in ['singleton CommunityPresets 1.0 singletons/system/CommunityPresets.qml']:
        if line not in text:
            text += '\n' + line + '\n'
    registry.write_text(text)
    shell = project / 'shell.qml'
    shell.write_text(SHELL)
    runtime = root / 'runtime'
    runtime.mkdir(mode=0o700)
    settings = root / 'settings.json'
    settings.write_text('{}')
    env = os.environ.copy()
    env.pop('WAYLAND_DISPLAY', None)
    env['DBUS_SESSION_BUS_ADDRESS'] = 'unix:path=' + str(runtime / 'no-bus')
    env.update(HOME=str(root), XDG_CONFIG_HOME=str(root / 'config'), XDG_STATE_HOME=str(root / 'state'), XDG_DATA_HOME=str(root / 'data'), XDG_CACHE_HOME=str(root / 'cache'), XDG_RUNTIME_DIR=str(runtime), QT_QPA_PLATFORM='offscreen', SERPANTINUM_DIR=str(root / 'src'), QS_SETTINGS=str(settings), PRESET_TEST_FILE=fixture.stdout.strip(), XDG_DOWNLOAD_DIR=str(root / 'downloads'))
    env.update(QS_STATE_DIR=str(root / 'state/serpantinum'), QS_CACHE_DIR=str(root / 'cache/serpantinum'))
    result = run(['qs', '-p', str(shell), '--no-color'], env=env)
    output = result.stdout + result.stderr
    assert result.returncode == 0 and 'PRESET_RUNTIME_OK' in output and 'PRESET_FAIL' not in output, output
    errors = ('ReferenceError:', 'TypeError:', 'is not a type', 'Cannot assign to', 'Binding loop detected')
    assert not any(error in output for error in errors), output
    preset = next((root / 'state/serpantinum/community-presets').glob('*/preset.json'))
    installed = json.loads(preset.read_text())
    assert installed['widgets'] == [{'type': 'image', 'wImage': 'image-0'}]
    assert installed['lockscreen']['items'][1]['iimage'] == 'image-0'
    preview = run(['magick', 'identify', '-format', '%w %h', str(preset.parent / 'preview.jpg')])
    assert preview.returncode == 0, preview.stderr
    assert preview.stdout == '10 1600'
    exported = root / 'downloads/Runtime_setup.serp.zip'
    with zipfile.ZipFile(exported) as z:
        doc = json.loads(z.read('preset.json'))
        assert 'general' not in doc['settings']
        assert 'apps' not in doc['settings']['dock']
        assert 'command' not in doc['settings'].get('bar', {}).get('modules', [{}])[0], doc['settings']
        assert doc['widgets'][0]['wImage'] == 'image-0'
        assert doc['lockscreen']['items'][1]['iimage'] == 'image-1'
        assert '/personal/' not in z.read('preset.json').decode()
    roundtrip = run(['python3', '-I', '-c', embedded('extractScript'), str(exported), str(root / 'roundtrip')])
    assert roundtrip.returncode == 0, roundtrip.stderr


def exercise_handler(root):
    tools = root / 'tools'
    tools.mkdir()
    log = root / 'calls'
    qs = tools / 'quickshell'
    qs.write_text('#!/bin/bash\nprintf "%s\\n" "$@" > "$PRESET_CALLS"\n')
    qs.chmod(0o700)
    for tool in ('update-mime-database', 'update-desktop-database'):
        path = tools / tool
        path.write_text('#!/bin/bash\nexit 0\n')
        path.chmod(0o700)
    mime = tools / 'xdg-mime'
    mime.write_text('#!/bin/bash\nif [[ "$1" == query ]]; then printf "existing.desktop\\n"; else printf "%s\\n" "$*" >> "$PRESET_MIME_CALLS"; fi\n')
    mime.chmod(0o700)
    env = os.environ.copy()
    env.update(PATH=str(tools) + ':' + env['PATH'], HOME=str(root), XDG_DATA_HOME=str(root / 'data'), SERPANTINUM_QUICKSHELL=str(qs), PRESET_CALLS=str(log), PRESET_MIME_CALLS=str(root / 'mimecalls'))
    handler = str(ROOT / 'src/scripts/preset_url.sh')
    assert run(['bash', handler, '--register'], env=env).returncode == 0
    assert not (root / 'mimecalls').exists(), 'Existing MIME defaults were overwritten'
    assert (root / 'data/applications/serpantinum-url.desktop').exists()
    assert run(['bash', handler, 'serpantinum://preset/abc123?from=test'], env=env).returncode == 0
    assert log.read_text().splitlines()[-2:] == ['install', 'abc123']
    bundle = root / 'a space.serp.zip'
    bundle.write_bytes(b'zip')
    assert run(['bash', handler, bundle.as_uri()], env=env).returncode == 0
    assert log.read_text().splitlines()[-2:] == ['installFile', str(bundle)]
    for url in ('file://foreign/a.serp.zip', 'serpantinum://preset/../../bad', 'file:///tmp/a.serp.zip%00'):
        assert run(['bash', handler, url], env=env).returncode != 0, url
    mime.write_text('#!/bin/bash\nif [[ "$1" != query ]]; then printf "%s\\n" "$*" >> "$PRESET_MIME_CALLS"; fi\n')
    assert run(['bash', handler, '--register'], env=env).returncode == 0
    assert (root / 'mimecalls').read_text().splitlines() == [
        'default serpantinum-url.desktop x-scheme-handler/serpantinum',
        'default serpantinum-url.desktop application/x-serpantinum-preset']


    # The desktop string layer unescapes before the Exec argument parser.
    # A literal backslash therefore needs four in the stored entry.
    special = root / r'with\backslash'
    special.mkdir()
    special_handler = special / 'preset_url.sh'
    shutil.copyfile(handler, special_handler)
    special_qs = special / 'quick"shell'
    shutil.copyfile(qs, special_qs)
    special_qs.chmod(0o700)
    special_env = dict(env, SERPANTINUM_QUICKSHELL=str(special_qs))
    assert run(['bash', str(special_handler), '--register'], env=special_env).returncode == 0
    desktop = root / 'data/applications/serpantinum-url.desktop'
    exec_line = next(line for line in desktop.read_text().splitlines() if line.startswith('Exec='))
    assert r'with\\\\backslash/quick\\"shell"' in exec_line, exec_line
    assert r'with\\\\backslash/preset_url.sh" %u' in exec_line, exec_line
    if shutil.which('desktop-file-validate'):
        result = run(['desktop-file-validate', str(desktop)])
        assert result.returncode == 0, result.stdout + result.stderr


def exercise_share_server(root, bundle):
    origin = 'https://serpantinum.dev'
    process = subprocess.Popen(['python3', '-I', '-c', embedded('shareServerScript'), str(bundle), origin, '5'], stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
    try:
        assert select.select([process.stdout], [], [], 2)[0], 'Share server did not start'
        port, token = process.stdout.readline().strip().split()
        url = 'http://127.0.0.1:' + port
        try:
            urlopen(url + '/wrong-token', timeout=2)
            raise AssertionError('Invalid token exposed bundle')
        except HTTPError as error:
            assert error.code == 404
        with urlopen(Request(url + '/' + token, method='OPTIONS', headers={'Origin': origin}), timeout=2) as response:
            assert response.headers['Access-Control-Allow-Origin'] == origin
            assert response.headers['Access-Control-Allow-Private-Network'] == 'true'
        with urlopen(Request(url + '/' + token, headers={'Origin': origin}), timeout=2) as response:
            assert response.headers['Access-Control-Allow-Origin'] == origin
            assert response.headers['Cache-Control'] == 'no-store'
            assert response.read() == bundle.read_bytes()
        assert process.wait(timeout=3) == 0
    finally:
        if process.poll() is None:
            process.terminate()
        process.communicate(timeout=2)


def main():
    with tempfile.TemporaryDirectory(prefix='serpantinum-presets-') as name:
        root = Path(name)
        backend = root / 'backend'
        backend.mkdir()
        bundle = exercise_backend(backend)
        exercise_share_server(backend, bundle)
        handler = root / 'handler'
        handler.mkdir()
        exercise_handler(handler)
        runtime = root / 'qml'
        runtime.mkdir()
        exercise_runtime(runtime, bundle)
    print('Community presets: archive safety, local/remote install, export roundtrip, URL associations, private sharing and QML backend apply with optional lock passed')


if __name__ == '__main__':
    main()
