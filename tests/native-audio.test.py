#!/usr/bin/env python3
"""Offline CLI contract tests: no real audio device or service is changed."""
import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
ADAPTER = ROOT / 'src/quickshell/media/native_audio.py'
LEGACY = ROOT / 'src/quickshell/media/equalizer.sh'
STATE = 'set 0 0 0 0 0 0 0 0 0 0 0.25 1 0 night 0 0\n'
FAKE = '''#!/usr/bin/env python3
import os, sys
from pathlib import Path
p=Path(os.environ['FAKE_STATE'])
with open(os.environ['FAKE_LOG'], 'a') as f: f.write(' '.join(sys.argv[1:])+'\\n')
a=sys.argv[1:]
if a == ['start']:
    p.write_text(os.environ['FAKE_INITIAL']); sys.exit(0)
if not p.exists(): sys.exit(1)
if a == ['ctl','get']: print(p.read_text().strip()); sys.exit(0)
if a[:2] == ['ctl','eq']:
    if os.environ.get('FAKE_REJECT'): print('error'); sys.exit(0)
    old=p.read_text().split(); p.write_text(' '.join(old[:1]+a[2:]+old[11:])+'\\n'); print('ok'); sys.exit(0)
if a[:1] == ['ctl'] and len(a)==3 and a[1] in ('balance','mono','swap','dynamics','bypass','dyneq'):
    if os.environ.get('FAKE_REJECT'): print('error'); sys.exit(0)
    old=p.read_text().split(); idx={'balance':11,'mono':12,'swap':13,'dynamics':14,'bypass':15,'dyneq':16}[a[1]]
    if not os.environ.get('FAKE_IGNORE'):
        old[idx]=a[2]; p.write_text(' '.join(old)+'\\n')
    print('ok'); sys.exit(0)
sys.exit(2)
'''


class NativeAudio(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        self.bin = self.root / 'bin'; self.bin.mkdir()
        self.runtime = self.root / 'runtime'; self.runtime.mkdir(mode=0o700)
        self.home = self.root / 'home'; self.home.mkdir()
        self.state = self.root / 'engine'; self.log = self.root / 'log'
        self.env = dict(os.environ, HOME=str(self.home), XDG_RUNTIME_DIR=str(self.runtime),
                        PATH=str(self.bin) + ':' + os.environ['PATH'], FAKE_STATE=str(self.state),
                        FAKE_LOG=str(self.log), FAKE_INITIAL=STATE)
        self.executable('pgrep', '#!/bin/sh\nexit "${FAKE_PGREP:-1}"\n')
        self.executable('serpantinum-audio', FAKE)

    def executable(self, name, body):
        p = self.bin / name; p.write_text(body); p.chmod(0o755)

    def call(self, *args):
        p = subprocess.run([sys.executable, str(ADAPTER), *map(str, args)], env=self.env,
                           text=True, capture_output=True, timeout=15)
        return json.loads(p.stdout)

    def calls(self):
        return self.log.read_text().splitlines() if self.log.exists() else []

    def test_read_does_not_start(self):
        self.assertEqual(self.call('get')['status'], 'offline')
        self.assertEqual(self.calls(), ['ctl get'])
        self.assertFalse(self.state.exists())

    def test_explicit_start_and_apply_preserve_other_dsp(self):
        self.assertEqual(self.call('start')['preset'], 'Flat')
        result = self.call('apply', *[5,7,5,2,1,0,0,0,1,2])
        self.assertEqual(result['preset'], 'Bass')
        self.assertEqual((result['balance'], result['mono'], result['dynamics']), (0.25, True, 'night'))
        self.assertIn('ctl eq 5.0 7.0 5.0 2.0 1.0 0.0 0.0 0.0 1.0 2.0', self.calls())
        self.assertEqual(self.calls().count('start'), 1)

    def test_easyeffects_conflict_and_check_failure(self):
        for code, status in [('0','conflict'), ('2','error')]:
            self.env['FAKE_PGREP'] = code
            self.assertEqual(self.call('start')['status'], status)
        self.assertEqual(self.calls(), [])

    def test_invalid_gains_and_inactive_apply(self):
        for bands in ([0]*9, [13]*10, ['nan']*10):
            self.assertEqual(self.call('apply', *bands)['status'], 'error')
        self.assertEqual(self.call('apply', *([0]*10))['status'], 'offline')
        self.assertNotIn('start', self.calls())

    def test_dynamic_bypass_and_bad_response(self):
        for line in (STATE.rstrip()[:-1] + '1\n', STATE.replace('night 0 0','night 1 0')):
            self.state.write_text(line)
            self.assertEqual(self.call('apply', *([0]*10))['status'], 'mode_blocked')
        self.state.write_text('unparseable')
        self.assertEqual(self.call('get')['status'], 'error')
        self.assertFalse(any(x.startswith('ctl eq') for x in self.calls()))

    def test_engine_rejection_never_reports_success(self):
        self.state.write_text(STATE); self.env['FAKE_REJECT'] = '1'
        self.assertEqual(self.call('apply', *([3]*10))['status'], 'error')
        self.assertEqual(self.state.read_text(), STATE)

    def test_stale_socket_blocks_start_and_legacy_mutations(self):
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as sock:
            sock.bind(str(self.runtime / 'serpantinum-audio.sock'))
            self.assertEqual(self.call('start')['status'], 'error')
            self.assertNotIn('start', self.calls())
            get = subprocess.run(['bash', str(LEGACY), 'get'], env=self.env, text=True, capture_output=True)
            self.assertEqual(json.loads(get.stdout)['status'], 'native_running')
            apply = subprocess.run(['bash', str(LEGACY), 'preset', 'Bass'], env=self.env, text=True, capture_output=True)
            self.assertNotEqual(apply.returncode, 0)
            self.assertFalse((self.home / '.local/share/easyeffects').exists())

    def test_individual_dsp_changes_preserve_other_values(self):
        self.state.write_text(STATE)
        for command, value, field, expected in (
            ('balance', '-0.4', 'balance', -0.4), ('mono', '0', 'mono', False),
            ('swap', '1', 'swap', True), ('dynamics', 'balanced', 'dynamics', 'balanced'),
            ('dyneq', '1', 'dynamic', True), ('bypass', '1', 'bypass', True),
            ('dyneq', '0', 'dynamic', False), ('bypass', '0', 'bypass', False),
        ):
            before = self.call('get')
            after = self.call('dsp', command, value)
            self.assertEqual(after['status'], 'ready')
            self.assertEqual(after[field], expected)
            self.assertEqual({k:v for k,v in before.items() if k != field}, {k:v for k,v in after.items() if k != field})

    def test_invalid_dsp_never_reaches_engine(self):
        self.state.write_text(STATE)
        for args in [('quit','1'), ('balance','nan'), ('balance','2'), ('mono','true'),
                     ('dynamics','loud'), ('swap','1','extra'), ('dyneq',)]:
            self.assertEqual(self.call('dsp', *args)['status'], 'error')
        self.assertEqual(self.calls(), [])

    def test_dsp_offline_conflict_and_unsupported(self):
        self.assertEqual(self.call('dsp','mono','1')['status'], 'offline')
        self.state.write_text(STATE.rstrip().rsplit(' ',1)[0]+'\n')
        self.assertFalse(self.call('get')['dynamicSupported'])
        self.assertEqual(self.call('dsp','dyneq','1')['status'], 'unsupported')
        self.env['FAKE_PGREP'] = '0'
        self.assertEqual(self.call('dsp','mono','0')['status'], 'conflict')
        self.assertFalse(any(x.startswith(('ctl dyneq','ctl mono')) for x in self.calls()))

    def test_dsp_rejects_false_acknowledgement(self):
        self.state.write_text(STATE)
        for flag in ('FAKE_REJECT', 'FAKE_IGNORE'):
            self.env[flag] = '1'
            self.assertEqual(self.call('dsp','mono','0')['status'], 'error')
            self.env.pop(flag)
        self.assertEqual(self.state.read_text(), STATE)

    def test_runtime_guard(self):
        self.runtime.chmod(0o755)
        self.assertEqual(self.call('start')['status'], 'error')
        self.assertNotIn('start', self.calls())


if __name__ == '__main__':
    unittest.main()
