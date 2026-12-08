#!/usr/bin/env python3
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / 'src/scripts/theming/app_themes.py'
GENERATOR = ROOT / 'src/scripts/wallpaper/matugen_generate.sh'
TEMPLATE = ROOT / 'src/assets/matugen/templates/serpantinum_matugen_colors.json.template'
PALETTE = dict(text='#f0f0f0', crust='#111111', surface0='#222222', surface1='#333333',
               red='#ff0000', blue='#aabbff', peach='#ffaa33', green='#44dd44',
               sapphire='#335599', yellow='#ffdd00', subtext0='#dddddd', subtext1='#bbbbbb',
               maroon='#bb3333', pink='#ff99cc', mauve='#aa44cc')


class AppThemeTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="app theme's ")
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.state = self.root / 'state'
        self.output = self.state / 'app-themes'
        self.palette = self.root / 'palette.json'
        self.palette.write_text(json.dumps(PALETTE))
        self.config = self.root / 'config'
        self.config.mkdir()
        self.personal = self.config / 'kitty.conf'
        self.personal.write_text('font_size 14\n')
        self.env = dict(os.environ, XDG_CONFIG_HOME=str(self.config), SERPANTINUM_APP_THEMES='')

    def run_apps(self, apps=None):
        cmd = [sys.executable, str(SCRIPT), '--state-dir', str(self.state), '--palette', str(self.palette)]
        if apps is not None:
            cmd += ['--apps', apps]
        return subprocess.run(cmd, env=self.env, text=True, capture_output=True)

    def test_default_does_not_create_state_or_read_palette(self):
        self.palette.unlink()
        self.assertEqual(self.run_apps().returncode, 0)
        self.assertFalse(self.state.exists())

    def test_all_formats_and_personal_config_unchanged(self):
        self.assertEqual(self.run_apps('kitty,foot,fuzzel').returncode, 0)
        kitty = (self.output / 'kitty.conf').read_text()
        foot = (self.output / 'foot.ini').read_text()
        fuzzel = (self.output / 'fuzzel.ini').read_text()
        self.assertIn('foreground #f0f0f0\n', kitty)
        self.assertIn('selection_foreground #000000\n', kitty)
        self.assertIn('color15 #f0f0f0\n', kitty)
        self.assertEqual(foot.count('regular0=333333\n'), 2)
        self.assertIn('background=222222ff\n', fuzzel)
        self.assertEqual(self.personal.read_text(), 'font_size 14\n')

    def test_wrapped_external_palette_matches_theme_backend_contract(self):
        self.palette.write_text(json.dumps({"colors": {key: {"default": {"hex": value}}
                                                       for key, value in PALETTE.items()}}))
        self.assertEqual(self.run_apps('kitty,foot,fuzzel').returncode, 0)
        self.assertIn('foreground #f0f0f0', (self.output / 'kitty.conf').read_text())

    def test_unknown_app_rejected_before_writes(self):
        self.assertNotEqual(self.run_apps('kitty,../escape').returncode, 0)
        self.assertFalse(self.state.exists())

    def test_invalid_color_preserves_previous_and_isolates_app_failure(self):
        self.assertEqual(self.run_apps('kitty,foot,fuzzel').returncode, 0)
        before = (self.output / 'kitty.conf').read_bytes()
        self.palette.write_text(json.dumps(dict(PALETTE, maroon='#123456\ninclude bad', blue='#123456')))
        self.assertNotEqual(self.run_apps('kitty,fuzzel').returncode, 0)
        self.assertEqual((self.output / 'kitty.conf').read_bytes(), before)
        self.assertIn('match=123456ff', (self.output / 'fuzzel.ini').read_text())

    def test_unmanaged_file_and_symlink_are_preserved(self):
        self.output.mkdir(parents=True)
        (self.output / 'kitty.conf').write_text('personal')
        (self.output / 'foot.ini').symlink_to(self.personal)
        self.assertNotEqual(self.run_apps('kitty,foot').returncode, 0)
        self.assertEqual((self.output / 'kitty.conf').read_text(), 'personal')
        self.assertTrue((self.output / 'foot.ini').is_symlink())
        self.assertEqual(self.personal.read_text(), 'font_size 14\n')

    def test_output_directory_symlink_refused(self):
        self.state.mkdir()
        self.output.symlink_to(self.config, target_is_directory=True)
        self.assertNotEqual(self.run_apps('fuzzel').returncode, 0)
        self.assertFalse((self.config / 'fuzzel.ini').exists())

    def test_idempotent_then_atomic_update(self):
        self.assertEqual(self.run_apps(' kitty,kitty ').returncode, 0)
        target = self.output / 'kitty.conf'
        before = target.stat()
        self.assertEqual(self.run_apps('kitty').returncode, 0)
        self.assertEqual(target.stat().st_mtime_ns, before.st_mtime_ns)
        self.palette.write_text(json.dumps(dict(PALETTE, text='#eeeeee')))
        self.assertEqual(self.run_apps('kitty').returncode, 0)
        self.assertIn('foreground #eeeeee', target.read_text())
        self.assertEqual(list(self.output.iterdir()), [target])

    def test_generator_accepts_partial_shell_palette(self):
        palette = {'red': '#123456'}
        args = ['bash', str(GENERATOR), 'static', str(self.state), str(self.palette),
                str(self.config / 'missing.toml'), str(TEMPLATE), json.dumps(palette), '{}']
        result = subprocess.run(args, env=self.env, text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(json.loads(self.palette.read_text()), palette)

    def test_generator_opt_in_and_failure_does_not_fail_shell_palette(self):
        args = ['bash', str(GENERATOR), 'static', str(self.state), str(self.palette),
                str(self.config / 'missing.toml'), str(TEMPLATE), json.dumps(PALETTE), '{}']
        for apps in ('', 'fuzzel', 'not-supported'):
            result = subprocess.run(args, env=dict(self.env, SERPANTINUM_APP_THEMES=apps),
                                    text=True, capture_output=True)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertEqual(json.loads(self.palette.read_text()), PALETTE)
            self.assertEqual((self.output / 'fuzzel.ini').exists(), apps != '')
        self.assertIn('Optional app theme generation failed', result.stderr)


if __name__ == '__main__':
    unittest.main()
