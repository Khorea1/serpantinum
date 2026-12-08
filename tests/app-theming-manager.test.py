#!/usr/bin/env python3
"""Test persisted app selection and explicit, reversible integration."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import tomllib
import plistlib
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
        self.assertEqual(len(result['apps']), 46)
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
            if path.suffix == '.jsonc':
                json.loads(text.split('\n', 1)[1])
            if path.suffix in ('.json', '.sublime-color-scheme'):
                json.loads(text)
            if path.suffix == '.tmTheme':
                plistlib.loads(text.encode())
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

    def vscode_settings(self, location='Code/User/settings.json', content=None):
        path = self.config / location
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(content if content is not None else json.dumps({
            'editor.fontSize': 16, 'workbench.colorTheme': 'Personal Theme',
            'workbench.colorCustomizations': {'editor.background': '#123456'},
        }))
        return path

    def test_vscode_explicit_integration_regenerates_and_restores(self):
        path = self.vscode_settings()
        path.chmod(0o640)
        original = path.read_text()
        row = next(a for a in self.call('enable', 'vscode')['apps'] if a['id'] == 'vscode')
        self.assertEqual(row['linkKind'], 'json')
        self.assertEqual(row['link'], 'available')
        self.assertEqual(path.read_text(), original)
        self.call('link', 'vscode')
        linked = json.loads(path.read_text())
        self.assertEqual(linked['workbench.colorTheme'], 'Personal Theme')
        self.assertEqual(linked['workbench.colorCustomizations']['focusBorder'], '#aabbff')
        self.assertTrue(linked['editor.tokenColorCustomizations']['textMateRules'])
        linked['editor.fontSize'] = 19
        path.write_text(json.dumps(linked))
        self.palette.write_text(json.dumps(dict(PALETTE, blue='#123456')))
        self.call('apply')
        current = json.loads(path.read_text())
        self.assertEqual(current['workbench.colorCustomizations']['focusBorder'], '#123456')
        self.assertEqual(current['editor.fontSize'], 19)
        before = path.read_bytes()
        self.call('apply')
        self.assertEqual(path.read_bytes(), before)
        self.call('disable', 'vscode')
        expected = json.loads(original)
        expected['editor.fontSize'] = 19
        self.assertEqual(json.loads(path.read_text()), expected)
        self.assertEqual(path.stat().st_mode & 0o777, 0o640)
        self.assertFalse((self.state/'app-theme-json/vscode.json').exists())

    def test_vscode_refuses_jsonc_duplicate_keys_and_multiple_editors(self):
        self.call('enable', 'vscode')
        for contents in ('{ // my settings\n"editor.fontSize": 16}',
                         '{"editor.fontSize": 16,"editor.fontSize": 17}',
                         '{"editor.fontSize": NaN}'):
            path = self.vscode_settings(content=contents)
            self.call('link', 'vscode', ok=False)
            self.assertEqual(path.read_text(), contents)
        path = self.vscode_settings()
        other = self.vscode_settings('VSCodium/User/settings.json')
        first, second = path.read_bytes(), other.read_bytes()
        self.call('link', 'vscode', ok=False)
        self.assertEqual((path.read_bytes(), other.read_bytes()), (first, second))
        self.assertFalse((self.state/'app-theme-json').exists())

    def test_vscode_refuses_edited_managed_values_and_missing_file(self):
        path = self.vscode_settings()
        self.call('enable', 'vscode')
        self.call('link', 'vscode')
        edited = json.loads(path.read_text())
        edited['workbench.colorCustomizations']['focusBorder'] = '#abcdef'
        path.write_text(json.dumps(edited))
        before = path.read_bytes()
        self.call('apply', ok=False)
        self.call('disable', 'vscode', ok=False)
        self.assertEqual(path.read_bytes(), before)
        path.unlink()
        self.call('disable', 'vscode', ok=False)
        self.assertTrue((self.state/'app-theme-json/vscode.json').exists())

    def test_vscode_refuses_symlink_and_readonly_file(self):
        self.call('enable', 'vscode')
        path = self.vscode_settings()
        before = path.read_bytes()
        path.chmod(0o444)
        self.call('link', 'vscode', ok=False)
        personal = self.root/'personal.json'
        path.rename(personal)
        path.symlink_to(personal)
        self.call('link', 'vscode', ok=False)
        self.assertEqual(personal.read_bytes(), before)

    def test_vscode_custom_template_cannot_edit_unrelated_settings(self):
        path = self.vscode_settings()
        self.call('enable', 'vscode')
        self.call('link', 'vscode')
        original = path.read_bytes()
        theme = self.target('vscode').read_bytes()
        custom = Path(self.call('customize', 'vscode')['editPath'])
        custom.write_text('{"editor.fontSize": 20}')
        self.call('apply', ok=False)
        self.assertEqual(path.read_bytes(), original)
        self.assertEqual(self.target('vscode').read_bytes(), theme)

    def test_browser_generation_does_not_touch_profiles(self):
        profile = self.root/'profile/chrome'
        profile.mkdir(parents=True)
        css = profile/'userChrome.css'
        css.write_text('/* personal */')
        for app in ('firefox', 'zen-browser'):
            self.call('enable', app)
            before = self.target(app).read_text()
            self.assertIn('--toolbar-color:', before)
            self.call('link', app, ok=False)
        self.palette.write_text(json.dumps(dict(PALETTE, blue='#123456')))
        self.call('apply')
        self.assertIn('#123456', self.target('zen-browser').read_text())
        self.assertEqual(css.read_text(), '/* personal */')

    def test_new_native_links_are_optional_and_reversible(self):
        for app, dest in [('emacs','emacs/serpantinum-theme.el'), ('rio','rio/themes/serpantinum.toml'),
                          ('halloy','halloy/themes/serpantinum.toml'), ('aerc','aerc/stylesets/serpantinum'),
                          ('kakoune','kak/colors/serpantinum.kak')]:
            path = self.config/dest
            self.call('enable', app)
            self.assertFalse(path.exists())
            self.call('link', app)
            self.assertEqual(path.readlink(), self.target(app))
            self.call('disable', app)
            self.assertFalse(path.is_symlink())

    def test_strict_json_ownership_and_native_link(self):
        self.call('enable', 'glow')
        self.call('link', 'glow')
        target = self.target('glow')
        link = self.config/'glow/serpantinum.json'
        self.assertEqual(link.readlink(), target)
        self.assertEqual(json.loads(link.read_text())['heading']['color'], '#aabbff')
        self.palette.write_text(json.dumps(dict(PALETTE, blue='#123456')))
        self.call('apply')
        self.assertEqual(json.loads(link.read_text())['heading']['color'], '#123456')
        target.write_text('{"personal": true}')
        self.call('apply', ok=False)
        self.assertEqual(target.read_text(), '{"personal": true}')
        self.call('disable', 'glow')
        self.assertFalse(link.is_symlink())

    def test_json_never_adopts_preexisting_file(self):
        target = self.target('claude-code')
        target.parent.mkdir(parents=True)
        target.write_text('{"name":"Personal"}')
        self.call('enable', 'claude-code', ok=False)
        self.assertEqual(target.read_text(), '{"name":"Personal"}')
        self.assertFalse((self.state/'app-theme-ownership/claude-code.sha256').exists())

    def test_bat_theme_is_valid_plist_and_link_reversible(self):
        self.call('enable', 'bat')
        self.call('link', 'bat')
        path = self.config/'bat/themes/serpantinum.tmTheme'
        self.assertEqual(plistlib.loads(path.read_bytes())['name'], 'Serpantinum')
        self.call('disable', 'bat')
        self.assertFalse(path.is_symlink())

    def test_bat_reload_is_explicit_and_requires_owned_link(self):
        binary_dir = self.root/'bin'
        binary_dir.mkdir()
        log = self.root/'bat.log'
        bat = binary_dir/'bat'
        bat.write_text('#!/bin/sh\nprintf "%s\\n" "$@" > "$BAT_TEST_LOG"\n')
        bat.chmod(0o755)
        env = dict(self.env, PATH=str(binary_dir)+':'+self.env['PATH'], BAT_TEST_LOG=str(log))
        self.call('enable', 'bat', env=env)
        self.call('reload', 'bat', env=env, ok=False)
        self.call('link', 'bat', env=env)
        self.call('apply', env=env)
        self.assertFalse(log.exists())
        result = self.call('reload', 'bat', env=env)
        self.assertEqual(log.read_text().splitlines(), ['cache', '--build'])
        self.assertTrue(next(a for a in result['apps'] if a['id']=='bat')['canReload'])
        self.call('reload', 'kitty', env=env, ok=False)
        self.call('disable', 'bat', env=env)
        self.call('reload', 'bat', env=env, ok=False)

    def browser_profile(self, name):
        profile = self.root / name
        profile.mkdir()
        (profile / 'prefs.js').write_text('// browser preferences\n')
        return profile

    def test_browser_profile_link_regenerate_and_restore(self):
        profile = self.browser_profile('Firefox profile with spaces')
        chrome = profile / 'chrome'
        chrome.mkdir()
        config = chrome / 'userChrome.css'
        original = b'/* personal rules */\n#foo { color: red; }'
        config.write_bytes(original)
        config.chmod(0o640)
        self.call('enable', 'firefox')
        self.assertEqual(config.read_bytes(), original)
        self.call('link', 'firefox', ok=False)
        result = self.call('link', 'firefox', extra=('--profile', str(profile)))
        row = next(a for a in result['apps'] if a['id'] == 'firefox')
        self.assertEqual((row['link'], row['linkKind'], row['config']), ('linked', 'profile', str(profile)))
        link = chrome / 'serpantinum.css'
        self.assertTrue(link.is_symlink())
        before = link.read_bytes()
        self.palette.write_text(json.dumps(dict(PALETTE, blue='#123456')))
        self.call('apply')
        self.assertNotEqual(link.read_bytes(), before)
        self.assertIn(b'#123456', link.read_bytes())
        self.call('disable', 'firefox')
        self.assertFalse(link.is_symlink())
        self.assertEqual(config.read_bytes(), original)
        self.assertEqual(config.stat().st_mode & 0o777, 0o640)
        self.assertEqual((profile/'prefs.js').read_text(), '// browser preferences\n')

    def test_browser_created_css_removed_only_if_empty_after_unlink(self):
        profile = self.browser_profile('Zen profile')
        self.call('enable', 'zen-browser')
        self.call('link', 'zen-browser', extra=('--profile', str(profile)))
        css = profile/'chrome/userChrome.css'
        self.assertTrue(css.exists())
        self.call('unlink', 'zen-browser')
        self.assertFalse(css.exists())
        self.call('link', 'zen-browser', extra=('--profile', str(profile)))
        with css.open('a') as f:
            f.write('/* personal addition */\n')
        self.call('unlink', 'zen-browser')
        self.assertEqual(css.read_text(), '/* personal addition */\n')

    def test_browser_refuses_edited_import_and_switching_profile(self):
        profile = self.browser_profile('first')
        other = self.browser_profile('second')
        self.call('enable', 'firefox')
        self.call('link', 'firefox', extra=('--profile', str(profile)))
        self.call('link', 'firefox', extra=('--profile', str(other)), ok=False)
        config = profile/'chrome/userChrome.css'
        config.write_text(config.read_text().replace('serpantinum.css', 'personal.css'))
        self.call('disable', 'firefox', ok=False)
        self.assertTrue((profile/'chrome/serpantinum.css').is_symlink())
        self.assertIn('personal.css', config.read_text())
        self.assertFalse((other/'chrome').exists())

    def test_profile_refuses_conflicts_symlinks_and_non_profile(self):
        profile = self.browser_profile('profile')
        chrome = profile/'chrome'
        chrome.mkdir()
        config = chrome/'userChrome.css'
        config.write_text('@import url("serpantinum.css");\n')
        self.call('enable', 'firefox')
        self.call('link', 'firefox', extra=('--profile', str(profile)), ok=False)
        config.write_text('/* personal CSS */\n')
        config.chmod(0o400)
        self.call('link', 'firefox', extra=('--profile', str(profile)), ok=False)
        config.chmod(0o600)
        link = chrome/'serpantinum.css'
        link.symlink_to(self.target('firefox'))
        self.call('link', 'firefox', extra=('--profile', str(profile)), ok=False)
        self.assertTrue(link.is_symlink())
        alias = self.root/'alias'
        alias.symlink_to(profile, target_is_directory=True)
        self.call('link', 'firefox', extra=('--profile', str(alias)), ok=False)
        self.call('link', 'firefox', extra=('--profile', str(self.config)), ok=False)
        self.assertEqual(config.read_text(), '/* personal CSS */\n')
        self.assertFalse((self.state/'app-theme-profiles/firefox.json').exists())

    def test_obsidian_link_updates_and_never_edits_settings(self):
        vault = self.root/'My vault'
        config = vault/'.obsidian'
        config.mkdir(parents=True)
        appearance = config/'appearance.json'
        original = '{"enabledCssSnippets":["personal"]}'
        appearance.write_text(original)
        self.call('enable', 'obsidian')
        self.call('link', 'obsidian', extra=('--profile', str(vault)))
        link = config/'snippets/serpantinum.css'
        self.assertTrue(link.is_symlink())
        before = link.read_bytes()
        self.palette.write_text(json.dumps(dict(PALETTE, blue='#123456')))
        self.call('apply')
        self.assertNotEqual(link.read_bytes(), before)
        self.call('disable', 'obsidian')
        self.assertFalse(link.is_symlink())
        self.assertEqual(appearance.read_text(), original)

    def test_yazi_flavor_link_updates_both_files_and_unlinks(self):
        self.call('enable', 'yazi')
        self.call('link', 'yazi')
        destination = self.config/'yazi/flavors/serpantinum.yazi'
        self.assertTrue(destination.is_symlink())
        flavor, preview = destination/'flavor.toml', destination/'tmtheme.xml'
        self.assertIn('filetype', tomllib.loads(flavor.read_text()))
        self.assertEqual(plistlib.loads(preview.read_bytes())['name'], 'Serpantinum')
        original = [p.read_bytes() for p in (flavor, preview)]
        self.palette.write_text(json.dumps(dict(PALETTE, blue='#123456')))
        self.call('apply')
        self.assertTrue(all(p.read_bytes() != b for p,b in zip((flavor,preview),original)))
        self.assertEqual(self.target('yazi').read_bytes(), flavor.read_bytes())
        self.call('disable', 'yazi')
        self.assertFalse(destination.is_symlink())
        self.assertTrue(self.target('yazi').exists())

    def test_yazi_refuses_personal_flavor_and_modified_generated_file(self):
        self.call('enable', 'yazi')
        destination = self.config/'yazi/flavors/serpantinum.yazi'
        destination.mkdir(parents=True)
        (destination/'personal.toml').write_text('personal')
        self.call('link', 'yazi', ok=False)
        self.assertEqual((destination/'personal.toml').read_text(), 'personal')
        generated = self.state/'app-themes/serpantinum.yazi/flavor.toml'
        generated.write_text(generated.read_text() + '# personal edit\n')
        self.call('apply', ok=False)
        self.assertTrue(generated.read_text().endswith('# personal edit\n'))

    def test_gtk_explicit_import_and_restoration(self):
        gtk = self.config/'gtk-4.0'
        gtk.mkdir()
        css = gtk/'gtk.css'
        original = b'/* personal */\nbutton { padding: 3px; }'
        css.write_bytes(original)
        self.call('enable', 'gtk')
        self.assertEqual(css.read_bytes(), original)
        self.call('link', 'gtk', extra=('--profile', str(gtk)))
        self.assertIn(b'@import url("serpantinum.css");', css.read_bytes())
        link = gtk/'serpantinum.css'
        self.assertTrue(link.is_symlink())
        before = link.read_bytes()
        self.palette.write_text(json.dumps(dict(PALETTE, blue='#123456')))
        self.call('apply')
        self.assertNotEqual(link.read_bytes(), before)
        self.call('disable', 'gtk')
        self.assertEqual(css.read_bytes(), original)
        self.assertFalse(link.is_symlink())
        self.assertFalse((self.config/'gtk-3.0').exists())

    def test_gtk_refuses_other_dirs_and_symlinked_css(self):
        gtk = self.config/'gtk-3.0'
        gtk.mkdir()
        personal = self.root/'personal.css'
        personal.write_text('button {}')
        (gtk/'gtk.css').symlink_to(personal)
        self.call('enable', 'gtk')
        self.call('link', 'gtk', extra=('--profile', str(self.root)), ok=False)
        self.call('link', 'gtk', extra=('--profile', str(gtk)), ok=False)
        self.assertEqual(personal.read_text(), 'button {}')
        self.assertFalse((gtk/'serpantinum.css').exists())

    def test_qt5_link_remains_owned_when_qt6_appears(self):
        (self.config/'qt5ct').mkdir()
        self.call('enable', 'qt')
        self.call('link', 'qt')
        link = self.config/'qt5ct/colors/serpantinum.conf'
        self.assertTrue(link.is_symlink())
        (self.config/'qt6ct').mkdir()
        row = next(a for a in self.call('list')['apps'] if a['id'] == 'qt')
        self.assertEqual(row['link'], 'linked')
        self.assertEqual(row['config'], str(link))
        self.call('disable', 'qt')
        self.assertFalse(link.is_symlink())
        self.assertFalse((self.config/'qt6ct/colors').exists())

    def test_kitty_reload_explicit_and_scoped_to_current_user(self):
        binary_dir = self.root/'bin'
        binary_dir.mkdir()
        log = self.root/'pkill.log'
        for name, script in [('kitty', '#!/bin/sh\nexit 0\n'), ('pkill', '#!/bin/sh\nprintf "%s " "$@" >> "$KITTY_TEST_LOG"\nprintf "\\n" >> "$KITTY_TEST_LOG"\n')]:
            binary = binary_dir/name
            binary.write_text(script)
            binary.chmod(0o755)
        env = dict(self.env, PATH=str(binary_dir)+':'+self.env['PATH'], KITTY_TEST_LOG=str(log))
        path = self.config/'kitty/kitty.conf'
        path.parent.mkdir()
        path.write_text('font_size 14\n')
        self.call('enable', 'kitty', env=env)
        self.call('reload', 'kitty', env=env, ok=False)
        self.call('link', 'kitty', env=env)
        self.call('apply', env=env)
        self.assertFalse(log.exists())
        self.call('reload', 'kitty', env=env)
        self.assertEqual([line.split() for line in log.read_text().splitlines()],
                         [['-USR1','-u',str(os.getuid()),'-x',name] for name in ('kitty','.kitty-wrapped')])
        self.call('disable', 'kitty', env=env)
        self.call('reload', 'kitty', env=env, ok=False)

    def test_gui_registration_and_translations(self):
        qml = (ROOT/'src/quickshell/guide/theme/ThemeAppsTab.qml').read_text()
        tab = (ROOT/'src/quickshell/guide/theme/ThemeTab.qml').read_text()
        singleton = (ROOT/'src/quickshell/singletons/theme/AppTheming.qml').read_text()
        self.assertIn('ThemeAppsTab { rootObj: themeTabRoot.rootObj }', tab)
        self.assertIn('singleton AppTheming 1.0', (ROOT/'src/quickshell/qmldir').read_text())
        self.assertIn('"--action", operation, "--json"', singleton)
        import re
        keys = set(re.findall(r'page\.t\("([a-z_]+)"\)', qml)) | {'title','appearance','description','failed','install_file','uninstall_file',
            'file_linked','file_modified','file_available','file_unavailable','confirm_file',
            'link_json','unlink_json','json_linked','json_modified','json_available','json_unavailable','confirm_json',
            'profile_path','link_profile','unlink_profile','profile_linked','profile_modified','profile_available','confirm_profile',
            'reload_bat','reload_kitty','gtk_path','link_gtk','unlink_gtk','gtk_linked','gtk_available','confirm_gtk'}
        for language in ('en','pt'):
            translations = json.loads((ROOT/f'src/assets/languages/{language}.json').read_text())['guide']['theme']['apps']
            self.assertFalse(keys - translations.keys())


if __name__ == '__main__':
    unittest.main()
