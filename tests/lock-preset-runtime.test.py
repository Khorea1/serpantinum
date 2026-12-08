import os
from pathlib import Path
import shutil
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[1]

SHELL = '''import QtQuick
import Quickshell
import "./"

ShellRoot {
    id: root
    property int phase: 0
    property var lock: null
    property var surface: null
    property var view: null

    function check(ok, label) {
        if (!ok) {
            console.log("LOCK_PRESET_FAIL", label);
            Qt.quit();
            throw new Error(label);
        }
    }
    function applyLayout() {
        check(LockLayoutStore.applyData({
            version: 3,
            ref: {w: 1920, h: 1080},
            panel: {x: 1000, y: 800, w: 600, h: 240, opacity: 0},
            screen: [{itype: "clock", ix: 400, iy: 200, iw: 300, ih: 200}],
            items: [
                {itype: "password", ix: 999999, iy: 999999, iw: 999999, ih: 1, iopacity: 0},
                {itype: "user", ix: 0, iy: 0, iw: 600, ih: 240}
            ]
        }), "load optional layout");
    }

    FloatingWindow {
        id: host
        implicitWidth: 800
        implicitHeight: 600
        visible: true
    }
    Component.onCompleted: {
        let component = Qt.createComponent("lock/LockProbe.qml");
        check(component.status === Component.Ready, "lock compile: " + component.errorString());
        lock = component.createObject(root);
        check(lock !== null, "create lock");
        surface = lock.testSurface.createObject(host.contentItem, {width: 800, height: 600});
        check(surface !== null, "create surface");
        view = surface.children[0];
    }
    Timer {
        interval: 100
        repeat: true
        running: true
        onTriggered: {
            if (!LockLayoutStore.loaded || !root.view || root.view.isPlayingIntro) return;
            let password = root.view.testPassword;
            if (root.phase === 0) {
                root.check(!root.view.customLockReady, "original lock is default");
                root.check(password.parent !== null, "default auth exists");
                root.check(CommunityPresets.lockscreenBackend === LockLayoutStore, "lock API registration");
                root.view.inputActive = true;
                password.insertText("a");
                root.check(password.text === "a", "default auth accepts typing");
                root.applyLayout();
                root.phase = 1;
            } else if (root.phase === 1) {
                root.check(root.view.customLockReady, "custom renderer ready");
                let host = root.view.testCustomLoader.item.passwordHost;
                root.check(password.parent === host, "real auth moved into preset");
                root.check(password.visible && password.width >= 160 && password.height >= 44 && password.scale === 1, "auth remains visible and readable");
                let pos = password.mapToItem(root.view, 0, 0);
                root.check(pos.x >= 0 && pos.y >= 0 && pos.x + password.width <= 800 && pos.y + password.height <= 600, "auth stays on screen");
                root.check(!root.view.testDefaultPanel.visible, "usable custom layout replaces default visuals");
                password.insertText("b");
                root.check(password.text === "ab", "custom auth preserves input");
                LockLayoutStore.reset();
                root.phase = 2;
            } else if (root.phase === 2) {
                root.check(!root.view.customLockReady, "reset restores original lock");
                root.check(password.visible && password.text === "ab", "reset preserves usable auth");
                root.applyLayout();
                root.phase = 3;
            } else if (root.phase === 3) {
                root.check(root.view.customLockReady, "custom renderer reloads");
                root.view.testCustomLoader.source = "missing-layout.qml";
                root.phase = 4;
            } else if (root.phase === 4) {
                root.check(!root.view.customLockReady, "missing renderer falls back");
                root.check(password.visible && root.view.testDefaultPanel.visible, "fallback restores default auth visuals");
                password.insertText("c");
                root.check(password.text === "abc", "fallback preserves usable auth");
                console.log("LOCK_PRESET_OK");
                Qt.quit();
            }
        }
    }
    Timer {
        interval: 6000
        running: true
        onTriggered: { console.log("LOCK_PRESET_FAIL timeout", root.phase); Qt.quit(); }
    }
}
'''


def exercise_lock(root):
    project = root / 'src/quickshell'
    shutil.copytree(ROOT / 'src/quickshell', project)
    assets = root / 'src/assets'
    assets.mkdir()
    for name in ('community', 'languages'):
        shutil.copytree(ROOT / 'src/assets' / name, assets / name)
    registry = project / 'qmldir'
    text = registry.read_text()
    for line in ('singleton CommunityPresets 1.0 singletons/system/CommunityPresets.qml',
                 'singleton LockLayoutStore 1.0 lock/redactor/LockLayoutStore.qml'):
        if line not in text:
            text += '\n' + line + '\n'
    registry.write_text(text)

    source = (project / 'lock/Lock.qml').read_text()
    source = source.replace('id: root\n', 'id: root\n    property alias testSurface: rootLock.surface\n', 1)
    source = source.replace('WlSessionLock {', 'Item {', 1)
    source = source.replace('locked: false\n', 'property bool locked: true\n', 1)
    source = source.replace('surface: Component {', 'property Component surface: Component {', 1)
    source = source.replace('WlSessionLockSurface {', 'Item {\n                property var screen: null\n                property var output: null', 1)
    source = source.replace('id: screenRoot\n', '''id: screenRoot
                    property alias testPassword: passwordInput
                    property alias testCustomLoader: customLockLoader
                    property alias testDefaultPanel: mainDashboardShell
''', 1)
    (project / 'lock/LockProbe.qml').write_text(source)
    shell = project / 'lock-probe.qml'
    shell.write_text(SHELL)
    runtime = root / 'runtime'
    runtime.mkdir(mode=0o700)
    settings = root / 'settings.json'
    settings.write_text('{}')
    env = os.environ.copy()
    env.pop('WAYLAND_DISPLAY', None)
    env.update(HOME=str(root), XDG_CONFIG_HOME=str(root / 'config'),
               XDG_STATE_HOME=str(root / 'state'), XDG_DATA_HOME=str(root / 'data'),
               XDG_CACHE_HOME=str(root / 'cache'), XDG_RUNTIME_DIR=str(runtime),
               QT_QPA_PLATFORM='offscreen', SERPANTINUM_DIR=str(root / 'src'),
               QS_SETTINGS=str(settings), QS_STATE_DIR=str(root / 'state/serpantinum'),
               QS_CACHE_DIR=str(root / 'cache/serpantinum'))
    result = subprocess.run(['qs', '-p', str(shell), '--no-color'], env=env,
                            capture_output=True, text=True, timeout=10)
    output = result.stdout + result.stderr
    assert result.returncode == 0 and 'LOCK_PRESET_OK' in output and 'LOCK_PRESET_FAIL' not in output, output
    for error in ('ReferenceError:', 'TypeError:', 'is not a type', 'Cannot assign to', 'Binding loop detected'):
        assert error not in output, output


def main():
    with tempfile.TemporaryDirectory(prefix='serpantinum-lock-preset-') as name:
        exercise_lock(Path(name))
    print('Optional lock: default authentication, custom layout, geometry, reset and missing-renderer fallback passed')


if __name__ == '__main__':
    main()
