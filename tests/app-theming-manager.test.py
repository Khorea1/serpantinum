#!/usr/bin/env python3
"""Test persisted app selection and explicit, reversible integration."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import tomllib
import unittest

ROOT = Path(__file__).resolve().parents[1]
SCRIPT = ROOT / 'src/scripts/theming/app_themes.py'
GENERATOR = ROOT / 'src/scripts/wallpaper/matugen_generate.sh'
TEMPLATE = ROOT / 'src/assets/matugen/templates/serpantinum_matugen_colors.json.template'
PALETTE = dict(text='#f0f0f0', crust='#111111', surface0='#222222', surface1='#333333',
               red='#ff0000', blue='#aabbff', peach='#ffaa33', green='#44dd44',
               sapphire='#335599', yellow='#ffdd00', subtext0='#dddddd', subtext1='#bbbbbb',
               maroon='#bb3333', pink='#ff99cc', mauve='#aa44cc',
               base='#191919', mantle='#181818', surface2='#444444', overlay2='#888888', teal='#44bbbb')


class ManagerTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix='serp-apps-', dir='/tmp')
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.state = self.root / 'state'
        self.config = self.root / 'config'
        self.config.mkdir()
        self.palette = self.root / 'palette.json'
        self.palette.write_text(json.dumps(PALETTE))
        self.env = dict(os.environ, XDG_CONFIG_HOME=str(self.config),
                        XDG_DATA_HOME=str(self.root / 'data'), SERPANTINUM_APP_THEMES='')

    def call(self, action, app=None, env=None, ok=True, extra=()):
        cmd = [sys.executable, str(SCRIPT), '--state-dir', str(self.state), '--palette',
               str(self.palette), '--action', action, '--json', *extra]
        if app:
            cmd += ['--app', app]
        result = subprocess.run(cmd, env=env or self.env, text=True, capture_output=True, timeout=10)
        self.assertEqual(result.returncode == 0, ok, result.stderr)
        return json.loads(result.stdout)

    def target(self, app):
        manifest = json.loads((ROOT / f'src/assets/matugen/apps/{app}/app.json').read_text())
        return self.state / 'app-themes' / manifest['output']

    def test_catalog_is_read_only_and_all_templates_render(self):
        result = self.call('list')
        self.assertFalse(self.state.exists())
        self.assertEqual(len(result['apps']), 29)
        self.assertTrue(all(not app['enabled'] for app in result['apps']))
        ids = [app['id'] for app in result['apps']]
        result = self.call('apply', extra=('--apps', ','.join(ids)))
        self.assertTrue(all(app['generated'] for app in result['apps']))
        for app in ids:
            path = self.target(app)
            text = path.read_text()
            self.assertNotIn('{{', text)
            self.assertNotIn('}}', text)
            if path.suffix == '.toml':
                tomllib.loads(text)
            if path.suffix == '.sh':
                subprocess.run(['bash', '-n', str(path)], check=True)
        self.assertEqual(list(self.config.iterdir()), [])
        self.assertFalse((self.state / 'app-themes-selection.json').exists())

    def test_selection_persists_and_disabling_overrides_legacy_env(self):
        env = dict(self.env, SERPANTINUM_APP_THEMES='kitty')
        self.call('enable', 'foot', env=env)
        self.call('disable', 'kitty', env=env)
        self.assertEqual(json.loads((self.state/'app-themes-selection.json').read_text()), ['foot'])
        self.palette.write_text(json.dumps(dict(PALETTE, text='#eeeeee')))
        self.call('apply', env=env)
        self.assertIn('foreground=eeeeee', self.target('foot').read_text())
        self.assertFalse(self.target('kitty').exists())
        self.call('disable', 'foot', env=env)
        before = self.target('foot').read_bytes()
        self.palette.write_text(json.dumps(dict(PALETTE, text='#123456')))
        self.call('apply', env=env)
        self.assertEqual(self.target('foot').read_bytes(), before)

    def test_generator_refreshes_persisted_apps_without_environment(self):
        self.call('enable', 'fuzzel')
        palette = dict(PALETTE, blue='#123456')
        result = subprocess.run(['bash', str(GENERATOR), 'static', str(self.state), str(self.palette),
                                 str(self.config/'missing.toml'), str(TEMPLATE), json.dumps(palette), '{}'],
                                env=self.env, text=True, capture_output=True, timeout=15)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('match=123456ff', self.target('fuzzel').read_text())

    def test_customize_regenerate_and_reset_preserves_backup(self):
        self.call('enable', 'kitty')
        result = self.call('customize', 'kitty')
        custom = Path(result['editPath'])
        custom.write_text('foreground {{colors.primary.default.hex}}\n')
        self.call('apply')
        self.assertIn('foreground #aabbff', self.target('kitty').read_text())
        self.call('reset', 'kitty')
        self.assertFalse(custom.exists())
        backups = list((custom.parent/'backup').glob('kitty-*.template'))
        self.assertEqual(len(backups), 1)
        self.assertIn('{{colors.primary.default.hex}}', backups[0].read_text())
        self.assertIn('foreground #f0f0f0', self.target('kitty').read_text())

    def test_invalid_custom_template_isolated_and_persisted_error_clears(self):
        self.call('enable', 'kitty')
        self.call('enable', 'fuzzel')
        before = self.target('kitty').read_bytes()
        custom = Path(self.call('customize', 'kitty')['editPath'])
        custom.write_text('foreground {{unknown}}')
        self.palette.write_text(json.dumps(dict(PALETTE, blue='#123456')))
        self.call('apply', ok=False)
        self.assertEqual(self.target('kitty').read_bytes(), before)
        self.assertIn('match=123456ff', self.target('fuzzel').read_text())
        self.assertTrue(next(a for a in self.call('list')['apps'] if a['id']=='kitty')['error'])
        self.call('reset', 'kitty')
        self.assertFalse(next(a for a in self.call('list')['apps'] if a['id']=='kitty')['error'])

    def test_link_is_explicit_reversible_and_preserves_mode(self):
        for app, config, original in [('kitty','kitty/kitty.conf',b'font_size 14'),
                                      ('foot','foot/foot.ini',b'[main]\nfont=monospace\n')]:
            file = self.config / config
            file.parent.mkdir()
            file.write_bytes(original)
            file.chmod(0o640)
            self.call('enable', app)
            self.assertEqual(file.read_bytes(), original)
            self.call('link', app)
            linked = file.read_bytes()
            self.assertIn(b'serpantinum app-theme', linked)
            self.call('link', app)
            self.assertEqual(file.read_bytes(), linked)
            self.assertEqual(file.stat().st_mode & 0o777, 0o640)
            self.call('disable', app)
            self.assertEqual(file.read_bytes(), original)
            self.assertTrue(self.target(app).exists())

    def test_symlink_modified_block_and_missing_config_refused(self):
        self.call('enable', 'kitty')
        self.call('link', 'kitty', ok=False)
        self.assertFalse((self.config/'kitty').exists())
        personal = self.root/'personal.conf'
        personal.write_text('font_size 14\n')
        (self.config/'kitty').mkdir()
        config = self.config/'kitty/kitty.conf'
        config.symlink_to(personal)
        self.call('link', 'kitty', ok=False)
        self.assertEqual(personal.read_text(), 'font_size 14\n')
        config.unlink()
        config.write_text('font_size 14\n')
        self.call('link', 'kitty')
        edited = config.read_text().replace('include ', 'include other/')
        config.write_text(edited)
        self.call('disable', 'kitty', ok=False)
        self.assertEqual(config.read_text(), edited)
        self.assertEqual(json.loads((self.state/'app-themes-selection.json').read_text()), ['kitty'])

    def test_read_only_config_refused(self):
        self.call('enable', 'kitty')
        (self.config/'kitty').mkdir()
        config = self.config/'kitty/kitty.conf'
        original = 'font_size 14\n'
        config.write_text(original)
        config.chmod(0o444)
        self.call('link', 'kitty', ok=False)
        self.assertEqual(config.read_text(), original)
        self.assertEqual(config.stat().st_mode & 0o777, 0o444)

    def test_manual_reference_refused_without_duplicate(self):
        self.call('enable', 'kitty')
        (self.config/'kitty').mkdir()
        config = self.config/'kitty/kitty.conf'
        original = f'include {self.target("kitty")}\n'
        config.write_text(original)
        self.call('link', 'kitty', ok=False)
        self.assertEqual(config.read_text(), original)

    def test_live_link_follows_regeneration_and_disable_removes_only_link(self):
        app = 'neovim'
        dest = self.config / 'nvim/colors/serpantinum.lua'
        self.call('enable', app)
        self.assertFalse(dest.exists())
        self.call('link', app)
        self.assertTrue(dest.is_symlink())
        self.assertEqual(dest.readlink(), self.target(app))
        self.assertIn('#aabbff', dest.read_text())
        self.palette.write_text(json.dumps(dict(PALETTE, blue='#123456')))
        self.call('apply')
        self.assertIn('#123456', dest.read_text())
        self.call('disable', app)
        self.assertFalse(dest.is_symlink())
        self.assertTrue(self.target(app).exists())

    def test_native_data_directory_and_idempotent_link(self):
        app = 'konsole'
        dest = self.root / 'data/konsole/Serpantinum.colorscheme'
        self.call('enable', app)
        self.call('link', app)
        self.call('link', app)
        self.assertTrue(dest.is_symlink())
        self.assertIn('[Color7Intense]', dest.read_text())
        self.call('unlink', app)
        self.assertFalse(dest.is_symlink())
        self.assertTrue(self.target(app).exists())

    def test_existing_regular_or_manual_symlink_is_never_adopted(self):
        app = 'helix'
        dest = self.config / 'helix/themes/serpantinum.toml'
        self.call('enable', app)
        dest.parent.mkdir(parents=True)
        dest.write_text('personal theme')
        self.call('link', app, ok=False)
        self.assertEqual(dest.read_text(), 'personal theme')
        dest.unlink()
        dest.symlink_to(self.target(app))
        self.call('link', app, ok=False)
        self.call('disable', app)
        self.assertTrue(dest.is_symlink())

    def test_symlink_parent_and_modified_owned_link_are_refused(self):
        app = 'helix'
        dest = self.config / 'helix/themes/serpantinum.toml'
        personal = self.root / 'personal'
        personal.mkdir()
        (self.config / 'helix').symlink_to(personal, target_is_directory=True)
        self.call('enable', app)
        self.call('link', app, ok=False)
        self.assertEqual(list(personal.iterdir()), [])
        (self.config / 'helix').unlink()
        self.call('link', app)
        dest.unlink()
        dest.write_text('replacement')
        self.call('disable', app, ok=False)
        self.assertEqual(dest.read_text(), 'replacement')

    def test_changed_xdg_location_does_not_forget_existing_link(self):
        app = 'helix'
        self.call('enable', app)
        self.call('link', app)
        env = dict(self.env, XDG_CONFIG_HOME=str(self.root / 'other-config'))
        self.call('link', app, env=env, ok=False)
        self.assertTrue((self.config / 'helix/themes/serpantinum.toml').is_symlink())
        self.assertFalse((self.root / 'other-config').exists())

    def test_gui_registration_and_translations(self):
        qml = (ROOT/'src/quickshell/guide/theme/ThemeAppsTab.qml').read_text()
        tab = (ROOT/'src/quickshell/guide/theme/ThemeTab.qml').read_text()
        singleton = (ROOT/'src/quickshell/singletons/theme/AppTheming.qml').read_text()
        self.assertIn('ThemeAppsTab { rootObj: themeTabRoot.rootObj }', tab)
        self.assertIn('singleton AppTheming 1.0', (ROOT/'src/quickshell/qmldir').read_text())
        self.assertIn('"--action", operation, "--json"', singleton)
        import re
        keys = set(re.findall(r'page\.t\("([a-z_]+)"\)', qml)) | {'title','appearance','description','failed','install_file','uninstall_file',
            'file_linked','file_modified','file_available','file_unavailable','confirm_file'}
        for language in ('en','pt'):
            translations = json.loads((ROOT/f'src/assets/languages/{language}.json').read_text())['guide']['theme']['apps']
            self.assertFalse(keys - translations.keys())


if __name__ == '__main__':
    unittest.main()
