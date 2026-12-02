#!/usr/bin/env python3
import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import select
import shutil
import subprocess
import sys
import tempfile
import time
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
FETCHER = ROOT / 'src/quickshell/watchers/sys_fetcher.sh'
BRIDGE = FETCHER.with_name('core_sysinfo.py')
spec = importlib.util.spec_from_file_location('core_sysinfo', BRIDGE)
core = importlib.util.module_from_spec(spec)
sys.dont_write_bytecode = True
spec.loader.exec_module(core)
SAMPLE = dict(cpu=12, ramPercent=34, ramGb=1.5, temp=44, netRx=123,
              netTx=456, diskPercent=78, diskUsedGb=9.5, diskTotalGb=12)


class CoreSysinfoTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(prefix='serp core ')
        self.addCleanup(self.tmp.cleanup)
        self.path = Path(self.tmp.name)
        self.binary = self.path / 'serpantinum-core'
        self.pid = self.path / 'pid'
        self.args = self.path / 'args'
        self.env = dict(os.environ, PATH=f'{self.path}:{os.environ["PATH"]}',
                        SERPANTINUM_SYSINFO_BACKEND='core', TEST_PID=str(self.pid),
                        TEST_ARGS=str(self.args))

    def mock(self, body):
        self.binary.write_text('#!/usr/bin/env python3\nimport os, sys, json, time\n'
                               'from pathlib import Path\n'
                               'Path(os.environ["TEST_PID"]).write_text(str(os.getpid()))\n'
                               'Path(os.environ["TEST_ARGS"]).write_text(json.dumps(sys.argv[1:]))\n'
                               f'sample = {SAMPLE!r}\n' + body)
        self.binary.chmod(0o755)

    def spawn(self, *args, env=None):
        p = subprocess.Popen(['bash', str(FETCHER), *args], env=env or self.env,
                             stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        p.pending = b""
        def cleanup():
            if p.poll() is None:
                p.terminate()
                try:
                    p.wait(timeout=3)
                except subprocess.TimeoutExpired:
                    p.kill()
                    p.wait()
            p.stdout.close()
            p.stderr.close()
        self.addCleanup(cleanup)
        return p

    def read(self, proc, timeout=5):
        deadline = time.monotonic() + timeout
        while b'\n' not in proc.pending:
            self.assertTrue(select.select([proc.stdout], [], [], max(0, deadline - time.monotonic()))[0], 'no sample received')
            chunk = os.read(proc.stdout.fileno(), 8192)
            self.assertTrue(chunk, 'stream closed')
            proc.pending += chunk
        line, proc.pending = proc.pending.split(b'\n', 1)
        line = line.decode().strip()
        self.assertEqual(len(line.split('|')), 9, line)
        return line

    def test_decode_maps_disk_and_network_fields(self):
        self.assertEqual(core.decode_record(json.dumps(SAMPLE)), '12|34|1.5|44|123|456|78|9.5|12')
        self.assertEqual(core.decode_record(json.dumps(SAMPLE), first=True), '12|34|1.5|44|0|0|78|9.5|12')

    def test_rejects_invalid_samples(self):
        for key, value in [('cpu', 101), ('cpu', 1.5), ('ramPercent', True), ('temp', '44'),
                           ('netRx', -1), ('ramGb', float('nan')), ('diskUsedGb', None),
                           ('temp', 2**31), ('netTx', float('inf'))]:
            with self.subTest(key=key, value=value):
                self.assertIsNone(core.decode_record(json.dumps(dict(SAMPLE, **{key: value}))))
        for invalid in ['[]', '{}', 'not JSON', b'\xff', 'null']:
            self.assertIsNone(core.decode_record(invalid))

    def test_default_and_one_shot_never_start_core(self):
        self.mock('raise SystemExit(99)\n')
        for args, env in [(('--stream', '2'), dict(self.env, SERPANTINUM_SYSINFO_BACKEND='local')),
                          ((), self.env)]:
            proc = self.spawn(*args, env=env)
            self.read(proc)
            self.assertFalse(self.pid.exists())

    def test_core_stream_and_shutdown(self):
        self.mock('print("invalid", flush=True)\nprint(json.dumps(sample), flush=True)\n'
                  'time.sleep(0.3)\nprint(json.dumps(sample), flush=True)\ntime.sleep(60)\n')
        proc = self.spawn('--stream', '2')
        self.assertEqual(self.read(proc), '12|34|1.5|44|0|0|78|9.5|12')
        self.assertEqual(self.read(proc), '12|34|1.5|44|123|456|78|9.5|12')
        self.assertEqual(json.loads(self.args.read_text()), ['watch', 'sysinfo', '--interval', '2'])
        pid = int(self.pid.read_text())
        proc.terminate()
        proc.wait(timeout=3)
        self.assertEqual(proc.returncode, 143)
        with self.assertRaises(ProcessLookupError):
            os.kill(pid, 0)
        self.assertNotIn('using local collector', proc.stderr.read().decode())

    def test_closed_stream_falls_back_to_real_local_collector(self):
        self.mock('print(json.dumps(sample), flush=True)\nraise SystemExit(1)\n')
        proc = self.spawn('--stream', '2')
        self.assertEqual(self.read(proc), '12|34|1.5|44|0|0|78|9.5|12')
        self.read(proc)
        proc.terminate()
        proc.wait(timeout=3)
        self.assertIn('using local collector', proc.stderr.read().decode())

    def test_stalled_and_malformed_streams_expire(self):
        for body in ['time.sleep(60)\n', 'while True:\n print("{}", flush=True)\n time.sleep(.03)\n']:
            self.mock(body)
            with patch.dict(os.environ, self.env), contextlib.redirect_stdout(io.StringIO()) as out:
                start = time.monotonic()
                reason = core.stream_core(str(self.binary), 2, timeout=1.5)
                self.assertLess(time.monotonic() - start, 4)
            self.assertIn('timed out', reason)
            self.assertEqual(out.getvalue(), '')
            with self.assertRaises(ProcessLookupError):
                os.kill(int(self.pid.read_text()), 0)

    def test_oversized_unterminated_record_is_rejected(self):
        self.mock('sys.stdout.write("x" * 70000); sys.stdout.flush(); time.sleep(60)\n')
        with patch.dict(os.environ, self.env):
            reason = core.stream_core(str(self.binary), 2, timeout=2)
        self.assertIn('oversized', reason)

    def test_missing_core_falls_back_without_recursion(self):
        # Hide all core binaries but retain the real local dependencies.
        with tempfile.TemporaryDirectory() as d:
            for name in ('bash', 'python3', 'dirname', 'df', 'awk'):
                Path(d, name).symlink_to(shutil.which(name))
            proc = self.spawn('--stream', '2', env=dict(self.env, PATH=d))
            self.read(proc)
            proc.terminate()
            proc.wait(timeout=3)
            self.assertIn('missing serpantinum-core', proc.stderr.read().decode())


if __name__ == '__main__':
    unittest.main()
