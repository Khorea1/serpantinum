<div align="center">
  <a href="https://ko-fi.com/ilyamiro">
    <img src="https://ko-fi.com/img/githubbutton_sm.svg" alt="ko-fi" />
  </a>
</div>

<div align="center">
  <img src="docs/assets/banner.png" alt="Serpantinum" width="850" />
</div>

## Previews

| | |
|---|---|
| ![Preview 1](docs/assets/previews/preview_1.png) | ![Preview 2](docs/assets/previews/preview_2.png) |
| ![Preview 3](docs/assets/previews/preview_3.png) | ![Preview 4](docs/assets/previews/preview_4.png) |

---

## Fork differences

This fork builds on the original [Serpantinum](https://github.com/ilyamiro/serpantinum). The baseline below is upstream commit [8c3ea64566e0a277bdf44065a6c489a850572875](https://github.com/ilyamiro/serpantinum/commit/8c3ea64566e0a277bdf44065a6c489a850572875), last incorporated into this fork on October 8, 2026. Upstream has continued to evolve since then, so these differences describe the fork relative to that shared baseline, not necessarily to upstream's current tip. Several optional features are adapted from [Mustafa2624's serpantinum-plus](https://github.com/Mustafa2624/serpantinum-plus) at [commit `1a4d80b`](https://github.com/Mustafa2624/serpantinum-plus/commit/1a4d80b9025fb6423008fb77ea8a41a9feeb2292).

| Area | Upstream baseline | This fork |
|---|---|---|
| Symbol picker | No unified emoji/glyph/kaomoji picker in this revision. | Adds emoji, Nerd Font glyph, and kaomoji tabs with search, category navigation, direct typing (`Alt+Enter`), and recently/frequently used symbols prioritized within the results. Category chips scroll to keep the active category visible. See the [picker source](src/quickshell/emoji/Emoji.qml). |
| Window picker | No dedicated window picker in this revision. | Adds a searchable window picker alongside the other popup tools. See [PickWindow.qml](src/quickshell/pickwindow/PickWindow.qml). |
| Window overview | No thumbnail overview in this revision. | Adds an optional `expose` bar module: custom window previews on Hyprland and the native overview on Niri. It remains hidden on Sway and leaves the searchable window picker and workspace indicators intact. Adapted from [Mustafa2624/serpantinum-plus](https://github.com/Mustafa2624/serpantinum-plus/tree/1a4d80b9025fb6423008fb77ea8a41a9feeb2292/custom/overlay/src/quickshell/bar/faces/expose). |
| Video downloader | No `ytdl` bar module. | Adds an opt-in downloader for video, audio, playlists and subtitles via `yt-dlp` and `ffmpeg`, with configurable download paths. [Setup](#optional-video-downloader-bar-module). |
| Compact system info | Includes the existing `sysmon` module, but no compact `sysinfo` module. | Adds an optional CPU/RAM/temperature readout on horizontal bars or a system-monitor launcher on vertical bars, with an optional command setting. Existing `sysmon` layouts are unchanged. [Setup](#optional-compact-system-info-bar-module). |
| Popup navigation | Launcher and clipboard are separate popups. | Adds a shared switcher for launcher, symbols, clipboard, and window picker, accessible through on-screen buttons or `Ctrl+H/L`. The symbol picker's categories use `Alt+H/L`. See [SelectorSwitcher.qml](src/quickshell/reusables/behavior/SelectorSwitcher.qml). |
| Quickactions: Snake | Quickactions has Draw, System Usage and Timer, but no Snake tab. | Adds an optional keyboard-controlled Snake game with levels and persistent local high scores. [Setup](#optional-snake-quickactions-tab). |
| Quickactions: Drop Shelf | No persistent drop shelf tab. | Adds an optional shelf for files, links and images, with drag-and-drop, saved entries and Undo for removals. [Setup](#optional-drop-shelf-quickactions-tab). |
| Quickactions: Music | No local music player tab. | Adds an optional player for local music with playlists and mpv playback, using isolated player processes per loaded tab. [Setup](#optional-local-music-player). |
| Quickactions: IPC | No monitor-targeted Quickactions IPC commands. | Adds explicit monitor or `cursor` selection for panel visibility, tabs, expansion and movement, with user-configured shortcuts. [Setup](#optional-quickactions-ipc-shortcuts). |
| Notifications | Already includes notifications and a Notification Center. | Extends the existing center with text, app, and date filters; grouped history; unread tracking; bulk, per-item, and group dismissal; and timed Do Not Disturb snoozes. See [NotificationCenter.qml](src/quickshell/notifications/NotificationCenter.qml). |
| Fonts | Discovers bundled fonts and files in Serpantinum's user-state directory. | Adds system fonts through Fontconfig alongside fonts in the user-state directory; selected font files are still loaded by the shell. See [ThemeBackend.qml](src/quickshell/singletons/theme/ThemeBackend.qml). |
| Matugen | Bundled templates manage several application configs. | Uses `$XDG_CONFIG_HOME/matugen` (default `~/.config/matugen`) when present. Without an external config, only the shell palette is generated; no application config is installed or overwritten by the fallback. |
| Wallpapers | Uses the QML wallpaper surface. | Adds optional `wallpaperBackend = "awww"` for static images. QML remains the default backend, handles videos, and serves as the fallback when the external command fails. Wallpaper requests and cache updates are serialized; the shell does not start or stop the external daemon. See [Wallpaper.qml](src/quickshell/singletons/theme/Wallpaper.qml). |
| Bar and widgets | Includes workspace indicators and a media widget. | Refines workspace and widget transitions, uses square workspace indicators, and collapses the media widget when there is no active media. The focused-window widget displays the current window title only, hides when the desktop is focused or the title is empty, and updates on Hyprland window-title changes. See [CurrentFocus.qml](src/quickshell/singletons/system/CurrentFocus.qml) and [current_focus.sh](src/scripts/current_focus.sh). |
| Multi-monitor behavior | Popup screen selection uses the compositor-specific path. | Adds a Wayland active-toplevel screen fallback for launcher, symbols, clipboard, and window picker, with the first available screen as a final fallback. |

The wallpaper picker offers Classic, Grid and Gallery layouts under Settings → Theme. Set `wallpaperPicker.style` to `classic`, `grid` or `gallery` (also available in the Nix module). Grid and Gallery share the original filters, online search and monitor selection. Click to select; double-click, Enter or Apply wallpaper applies the selection. Gallery supports muted video previews; Grid shows video posters. The classic layout remains the default.

The **Wallpaper carousel** in Settings → Theme is opt-in. It scans the selected local wallpaper directory (not subdirectories) and rotates independently on each connected output. Set `wallpaperCarousel.enabled = true`, `wallpaperCarousel.interval = 1800` (seconds, 10–604800), and optionally `wallpaperCarousel.includeVideos = true`. The same options are available in Nix. Each monitor avoids repeating images until its current cycle is exhausted. Manual changes reset that monitor's timer; disabling the carousel stops future rotations. History and deadlines are session-local. The existing wallpaper queue, Matugen integration and QML/awww backend selection are reused; performance mode disables the carousel together with the wallpaper engine.

The notification settings offer **Classic, Material and Christmas** card appearances for standard, screenshot, weather and update notifications. Use `notifications.defaultStyle`, `notifications.screenshotStyle`, `notifications.weatherStyle` and `notifications.updateStyle` with `classic`, `material` or `christmas` (also available through Nix). Classic preserves the fork's existing square cards. Material uses rounded cards, larger spacing and a colored accent; Christmas adds static festive accents using the current palette. The styles apply to popups and history without changing notification actions, persistence or Do Not Disturb. Use the existing test notification button to preview the standard style.

The dock launches a pinned application when clicked by default. To focus an
existing window instead, set `dock.focusRunning = true` in the settings JSON;
repeated clicks cycle matched windows, and unmatched applications still launch.
Niri and Sway use their compositor IPC, Hyprland uses its native integration,
and other Wayland compositors use foreign-toplevel support.

**Guide → General → Presets** saves and restores local settings and can import
or export `.serp.zip` bundles. Community presets can also be opened from
serpantinum preset links. The shell registers its file and link handlers in
the user's XDG data directory without replacing existing default handlers.
Review a preset before applying it: it can change appearance, widgets,
wallpapers and the optional lock layout. Machine-specific settings are not
included in shared bundles, and neither is notification policy: presets
cannot import or export notification rules, Do Not Disturb state, privacy
mode or history switches -- only notification position and card styles. Python 3, ImageMagick and `jq` are required;
video wallpaper previews additionally require FFmpeg.

> [!NOTE]
> The instructions below select this fork. The upstream version notification is informational; it does not install an update to the fork.

On Hyprland or Niri, open **Guide → Bar → Modules** and drag **Window overview** from the available modules into the bar layout, or add `"expose"` to your bar's configured module list. It is opt-in and will not appear in existing bar layouts until enabled. On Hyprland, click to view window previews, use the arrow keys to navigate, press Enter to focus the selection, or Escape to close. This custom overview requires Quickshell's Wayland screencopy capability and `hyprctl` for activation. On Niri, the same button toggles Niri's built-in overview via `niri msg action toggle-overview`; the custom thumbnail overlay is not used. The module never edits compositor keybindings or starts automatically.

---

### Optional compact system info bar module

The `sysinfo` module, adapted from serpantinum-plus, adds a compact CPU/RAM/temperature readout to a horizontal bar and a system-monitor button to a vertical bar. Add **System info** in the bar's module layout editor. Existing `sysmon` layouts are unchanged. The readout uses the shared `SysData` sampler and does not start a separate polling script.

Clicking the module can launch a terminal system monitor. Set `bar.sysinfoCommand` in the existing settings JSON to an **array of executable arguments**, for example `["foot", "-e", "btop"]`, `["alacritty", "-e", "btop"]`, or `["kitty", "-e", "btop"]`. The command is optional: without it, the module displays statistics but clicking does nothing. The configured terminal and `btop` must be installed. Strings or shell command lines are not accepted.

### Experimental Rust system sampler

The local SysData collector remains the default. If you already have
[`serpantinum-core` v0.8.1](https://github.com/ilyamiro/serpantinum-core/tree/v0.8.1)
installed, you can opt into its system-usage feed for a checkout session:

```sh
SERPANTINUM_SYSINFO_BACKEND=core SERPANTINUM_DIR="$PWD/src" bin/serpantinumd
```

This uses `serpantinum-core watch sysinfo` with the same sampling interval as the
local collector. Python 3 bridges its JSON stream to the existing nine-field
SysData contract. Missing executables, closed streams, malformed or stalled
feeds trigger the local fallback. The bridge terminates its watcher but does not
stop the shared Rust daemon. Unset the environment variable and restart the
shell to return to the default. No Rust service is installed automatically.

The Rust sampler aggregates network counters, unlike the fork's per-interface
collector; hotplug can therefore produce a different traffic reading. This
backend is experimental until tested on the target Wayland session. Audio,
gamma, clipboard, compositor state and brightness keep their existing backends.

### Optional Bluetooth pairing agent

Install [`serpantinum-core` v0.10.0](https://github.com/ilyamiro/serpantinum-core/tree/v0.10.0)
separately and make it available on `PATH`, then enable **Guide → General → Bluetooth
pairing agent**. This is off by default and does not install the core daemon.
When enabled, the agent registers as BlueZ's default pairing agent and presents
confirmation requests as notifications. Rejected, dismissed, locked-screen and
timed-out requests are not accepted. Disable it to release the agent.

### App theming

Open **Settings → Theme → App theming**. The page lists installed applications,
lets you browse/search the complete catalog, enable individual themes, regenerate
from the current palette, open generated files, and customize or reset templates.
All apps are disabled by default. The selection persists across shell restarts.

The catalog includes 46 entries: Kitty, Foot, Ghostty, Alacritty, WezTerm, Fish,
Fuzzel, Rofi, Wofi, Vicinae, Vim/Neovim, Helix, Btop, fzf, tmux, Starship, Zathura,
GTK, Atuin, Cava, Lazygit, lsd, Zellij, Qt (qt5ct / qt6ct), KDE, Konsole, native Neovim,
Obsidian, Micro, VS Code (including VSCodium, Code - OSS and Cursor), Firefox,
Zen Browser, Emacs, Rio, Halloy, aerc, Kakoune, Bat, Claude Code, Fastfetch,
Glow, k9s, Sublime Text, Superfile, spotify-player and Yazi. It is a fork-specific adaptation of
[upstream AppTheming](https://github.com/ilyamiro/serpantinum/blob/82c9fbd387a91226deba00c726ccd7e8b125f0a6/docs/configure/AppTheming.md),
with the same catalog IDs but not full integration parity.

Generated snippets live under `$QS_STATE_DIR/app-themes/` (default:
`~/.local/state/serpantinum/app-themes/`). Each app's Details panel shows its path
and manual integration instructions. Where an app expects its theme in its own
configuration directory, the **Install theme link** action is available for Helix,
WezTerm, Btop, Zellij, Atuin, Cava, Vicinae, Qt (qt5ct / qt6ct), KDE, Konsole, Neovim,
Micro, Emacs (XDG config), Rio, Halloy, aerc, Kakoune, Bat, Fastfetch, Glow,
k9s, Sublime Text, Superfile and Yazi. It creates a symbolic link to the generated file only after
confirmation; select the theme in the application. An existing file, link or
symlinked parent directory is never replaced. A recorded, unchanged link can
be removed explicitly or by disabling the app. For other apps, link the file
manually (or copy it if you only want a static snapshot). Some apps need a
restart or explicit theme reload, and KDE may copy the selected palette rather
than rereading the source on each update. Bat has an explicit **Rebuild Bat cache**
action after linking. Kitty has an explicit **Reload Kitty colors** action that
signals exact Kitty process names owned by the current user (SIGUSR1); no app is
restarted automatically. JSON and plist themes use ownership hashes instead of
comments to preserve valid syntax. Yazi generates a complete `serpantinum.yazi`
flavor directory with `flavor.toml` and `tmtheme.xml`; install its managed directory
link and set `dark = "serpantinum"` and `light = "serpantinum"` in `[flavor]` of
`theme.toml`. The legacy `yazi.toml` output is retained. The main flavor template
is customizable; the preview template is bundled. spotify-player requires a
manual merge. Claude Code requires a version supporting custom themes. Foot templates target 1.23+ and use the same
current palette for both modes. Some GTK themes may not honor all color roles. GTK supports an explicit link
for one existing `gtk-3.0` or `gtk-4.0` directory under `XDG_CONFIG_HOME`, with a
reversible marked import in `gtk.css`. The other version remains manual. GTK
settings, GSettings and theme packages are not changed. Qt uses an existing
qt5ct configuration directory if qt6ct is absent, otherwise defaults to qt6ct;
an existing managed link retains its recorded location. Select the generated
custom palette in the corresponding app.

For Kitty, Foot, Fuzzel, Ghostty, tmux and Zathura, an optional **Add include**
action inserts a marked block in an existing regular config file, only after
explicit confirmation. It never disables competing directives, creates an app's
main config, follows symlinked configs, or restarts applications. If the config
is managed externally, use manual integration instead. **Remove include** or
**Disable** removes an unchanged owned block; an edited block is refused.
Generated snippets remain after disabling so manual includes do not break.

VS Code and its variants have an explicit **Manage editor colors** action when
exactly one supported native `User/settings.json` already exists as writable,
strict JSON (no comments, trailing commas, duplicate keys or symlinks). It saves
and replaces only `workbench.colorCustomizations` and
`editor.tokenColorCustomizations`. Subsequent palette changes update those two
objects, while unrelated settings and the selected base theme are preserved.
**Restore editor colors** or disabling the app restores the original values
(including previously absent keys). JSON formatting can change. If a managed
value was edited, the integration refuses to overwrite or remove it. Recovery
values are stored in `$QS_STATE_DIR/app-theme-json/vscode.json`. JSONC, multiple
native editors and sandboxed installations require manual integration with the
generated JSONC fragment. The manager never creates a settings file.

For Firefox, LibreWolf, Floorp and Zen, open Details and enter the absolute
profile directory from `about:profiles` (it must contain `prefs.js`). **Link
profile theme** creates `chrome/serpantinum.css` as a live symlink and adds a
marked import to `chrome/userChrome.css` after confirmation. Enable
`toolkit.legacyUserProfileCustomizations.stylesheets` in `about:config` and
restart the browser. For Obsidian, enter the absolute vault directory containing
`.obsidian`, link the theme, then enable the snippet in Appearance. One profile
or vault per catalog entry is supported; unlink before switching. The manager
never edits browser preferences or Obsidian's settings. Existing theme files,
symlinked directories, read-only or conflicting CSS are refused. Unlinking or
disabling removes only the recorded link and unchanged import; other CSS is
preserved. Sandboxed apps may need explicit access to the theme path.

**Customize template** copies the built-in template to
`$QS_STATE_DIR/app-theme-templates/<app>.template` and opens the template folder.
Edit the file in your editor and click **Regenerate**. Template tokens support
flat palette roles (`{{blue}}`, `{{on_blue}}`, `{{text:strip}}`), `{{mode}}`,
and common Matugen color-role references (`{{colors.primary.default.hex}}`,
`hex_stripped`, `red`, `green`, `blue`). This is a restricted substitution
renderer, not the full Matugen template language. Reset backs up the custom
file before restoring the default. External Matugen configs remain authoritative.

The CLI still supports one-shot generation, e.g.:

```sh
state="${QS_STATE_DIR:-$HOME/.local/state/serpantinum}"
python3 src/scripts/theming/app_themes.py --state-dir "$state" \
  --palette "${QS_COLORS_JSON:-$state/qs_colors.json}" --apps kitty,foot,fuzzel
```

Use `--action list --json` to inspect the catalog, or `--action enable --app kitty`
to persist a selection. The legacy `SERPANTINUM_APP_THEMES` variable seeds the
selection only until the first persistent enable/disable operation. All later
successful Matugen generations update the persisted selection. App reloads and
manual configuration changes remain under your control.

### Integration regression checks

From the checkout root, run `bash tests/run-integration.sh --offline` for the
JavaScript and script-level regression tests. Use `--runtime` to also run the
isolated offscreen Quickshell suites (requires `qs` and its Qt plugins). These
commands do not launch the live desktop shell or run the installer. Full
Wayland acceptance, including Niri multi-monitor behavior and real optional
backends, must be tested separately before merging the integration.

### Unified screenshots on Niri

Use `serpantinum screenshot` as the entry point. The shipped Niri bindings use
`--region` for manual confirmation, `--quick` for capture on mouse release,
`--full` for the focused output, `--all` for all outputs, `--window` for the
focused window, and `--pick-window` for the searchable window picker. Window
capture requires Niri's `ScreenshotWindow` action (including `id` and `path`)
and `ScreenshotCaptured` event. The shell waits for the matching completion
before publishing the image. Niri may also update the clipboard itself.

The region selector works on the focused output. Drag inside the selection to
move it, or drag an edge/corner handle to resize. Enter confirms; Ctrl+C copies
only; Ctrl+S saves only; E opens Satty; Escape cancels. The image is cropped from
the frozen frame using its actual pixel dimensions, not captured a second time.
By default, confirmed images are saved under `Pictures/Screenshots` (or
`$XDG_PICTURES_DIR/Screenshots`) and copied to the clipboard. Use `--edit` to
open Satty, and `--video` to open the recording selector or stop a recording.
Grim, ImageMagick, Python, wl-clipboard and libnotify support the photo pipeline;
Satty and recording dependencies are needed only for their respective modes.

For local OCR, install Tesseract and the desired language models (e.g. `eng`
and `por`). Select a region and click the OCR icon or press O. Alternatively,
`serpantinum screenshot --ocr` opens the region selector in OCR mode;
`serpantinum screenshot --full --ocr` recognizes the focused output immediately.
The text replaces the clipboard contents, without saving the screenshot or
including recognized text in the notification. The UI language and English are
preferred when installed; set `SERPANTINUM_OCR_LANG=por+eng` in the shell
environment to override this choice. No models are downloaded automatically.


## Installation

> [!IMPORTANT]
> **Migrating from v1:** All previous configuration will be backed up and unused. Configuration of compositor settings such as monitors, keybinds, and autostart is now up to you, as the project migrated from being dotfiles to being a shell.

### Arch Linux and its derivatives

For Arch-based distributions (including systemd, OpenRC, and other init systems), clone the fork and review the installer before running it:

```bash
git clone https://github.com/Khorea1/serpantinum.git
cd serpantinum
```

After reviewing the checkout, start the installer:

```bash
bash install/install.sh
```

For an update, obtain and review the desired revision of the fork, then run its installer and choose the update option. The upstream version notification does not indicate that a compatible fork release is available. The upstream self-update and rollback engine is not integrated in this fork; there is no automatic update or rollback.

---

### NixOS

Serpantinum provides flake outputs, a NixOS module for system dependencies, and a Home Manager module for user configuration and service management.

#### 1. Add Flake Input

Add Serpantinum to your `flake.nix`:

```nix
{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    serpantinum.url = "github:Khorea1/serpantinum";
  };

  outputs = { self, nixpkgs, serpantinum, ... }: {
    nixosConfigurations.nixos = nixpkgs.lib.nixosSystem {
      system = "x86_64-linux";
      specialArgs = { inherit serpantinum; };
      modules = [
        ./configuration.nix
        serpantinum.nixosModules.default
      ];
    };
  };
}

```

#### 2. configuration.nix

Enable the NixOS module to configure system prerequisites:

```nix
{
  programs.serpantinum.enable = true;
}

```

If you prefer installing the package directly without the system module:

```nix
{ pkgs, serpantinum, ... }:

{
  environment.systemPackages = [
    serpantinum.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];
}

```

#### 3. Home Manager Configuration

```nix
{ serpantinum, ... }:

{
  imports = [
    serpantinum.homeManagerModules.default
  ];

  programs.serpantinum = {
    enable = true;
    systemd.enable = true;

    settings = {
      wallpaperDir = "/home/username/Pictures/Wallpapers";

      general = {
        language = "en";
        weatherUnit = "metric";
        weatherInterval = 30;
      };

      bar = {
        position = "top";
        style = "solid";
        width = 40;
        workspaceCount = 10;
        modules = {
          left = [ "workspaces" ];
          center = [ "time" ];
          right = [ "tray" [ "kb" "wifi" "bt" "vol" "bat" ] ];
        };
      };

      theme = {
        fontFamily = "Adwaita Mono";
        borderRadius = 12;
        matugen = true;
      };

      notifications = {
        dnd = false;
        position = "top right";
        sound = true;
      };
    };
  };
}

```

#### 4. Updating

Update the flake lockfile and rebuild your system:

```bash
nix flake update serpantinum
sudo nixos-rebuild switch --flake .

```

> **Note:** The automatic installer handles compositor integration on standard distributions. On NixOS / Home Manager, you must manually integrate compositor configs.
> Sample configs, autostart entries, and keybindings for supported window managers and compositors are available in the [compositors](compositors) directory.


#### Required autostart

Remember to add clipboard listeners and required services to your compositor's autostart configuration for the clipboard and the equalizer to work properly.

Example on Hyprland:

```lua
hl.on("hyprland.start", function()
  hl.exec_cmd("wl-paste --type text --watch cliphist store")
  hl.exec_cmd("wl-paste --type image --watch cliphist store")
  hl.exec_cmd("systemctl --user enable --now easyeffects")
end)

```
---

## Optional video downloader bar module

The `ytdl` module adds video, audio, playlist and subtitle downloads using
`yt-dlp` and `ffmpeg`. Install both executables separately, and install `wl-paste`
(for the paste button) and `notify-send` (for completion notifications) if needed.
These are optional dependencies; the module is disabled until explicitly added
to your bar configuration.

Add `ytdl` to a `bar.modules` group, for example:

```json
{
  "bar": {
    "modules": {
      "right": ["tray", "ytdl", ["kb", "wifi", "bt", "vol", "bat"]]
    },
    "ytdl": {
      "downloadDir": "/home/username/Downloads/YT"
    }
  }
}
```

This is a partial configuration example: keep your existing `left`, `center`,
and other bar settings. `bar.ytdl.downloadDir` is optional and must be an
absolute path. By default, downloads go into
`~/Downloads/YT/{Video,Audio,Transcript}`. Downloads and transcript files use
separate subdirectories. The module works on top, bottom, left and right bars;
outside clicks dismiss its panel through Hyprland's focus grab or the standard
Wayland popup grab on Niri and Sway.

The UI module was adapted from
[Mustafa2624/serpantinum-plus](https://github.com/Mustafa2624/serpantinum-plus)
(commit `1a4d80b`); its original implementation credits
[dlpwaters/omarchy-yt-downloader](https://github.com/dlpwaters/omarchy-yt-downloader)
(MIT).

## Optional Snake Quickactions tab

Quickactions includes Draw, System Usage and Timer tabs. The Snake game is
available as a fourth tab when enabled. In **Guide → General → Quickactions:
Snake**, turn on the switch. You can also enable it in your Serpantinum JSON
settings by adding the following fragment without replacing other settings:

```json
{
  "quickactions": {
    "snakeEnabled": true
  }
}
```

The game supports keyboard controls (arrow keys or WASD to move; Space to
pause/restart; M for mode, B for borders, F for food, R to reset), multiple
levels and local high scores. The game loads only while its tab is selected and
the Quickactions panel is expanded; closing the tab stops game timers and
releases the view. Scores are stored under
`$XDG_STATE_HOME/serpantinum/quickactions/snake/state.json`, or
`~/.local/state/serpantinum/quickactions/snake/state.json` by default. Every
screen uses the same saved score state; interactive testing is still needed
for simultaneous play on multiple monitors.

The Snake implementation is adapted from
[Mustafa2624/serpantinum-plus](https://github.com/Mustafa2624/serpantinum-plus)
(commit `1a4d80b`), with MIT-licensed logic credited in
[THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).

## Optional local Music player

Enable **Guide → General → Quickactions: Music** to add an on-demand Music tab
alongside the original Quickactions tabs, or set `quickactions.musicEnabled`
to `true` in the existing JSON settings:

```json
{
  "quickactions": {
    "musicEnabled": true
  }
}
```

The tab scans `$SERPANTINUM_MUSIC_DIR` if set, or `$HOME/Music` by default.
Python 3 is used for scanning; **mpv** is needed only when playback starts.
The player supports local playlists, seeking, shuffle and repeat. Each loaded
tab owns its own mpv process and private IPC socket; switching away or closing
the expanded panel stops only that tab's player. No MPRIS controls or compositor
keybindings are changed. Music state is not persisted between tab unloads.

Adapted from [Mustafa2624/serpantinum-plus](https://github.com/Mustafa2624/serpantinum-plus)
(commit `1a4d80b`), with private process ownership added for multi-monitor safety.
Functional validation on real Hyprland, Niri and Sway sessions remains pending.

## Optional Drop Shelf Quickactions tab

Enable **Guide → General → Quickactions: Drop Shelf**, or add the following to
your existing JSON settings without replacing other Quickactions options:

```json
{
  "quickactions": {
    "dropShelfEnabled": true
  }
}
```

Drag local files, web links or images into the shelf. Double-click an item to
open it, or drag it to another application. Dragging is a **copy** operation:
the shelf retains its entries even if the drop is cancelled. Removing an entry
or clearing the shelf requires an explicit button press, with Undo available
until the next removal or panel unload. Original files are never deleted.

The list is stored at `$XDG_STATE_HOME/serpantinum/dropshelf/shelf.json`
(default `~/.local/state/serpantinum/dropshelf/shelf.json`). Imported images
are kept in `$XDG_DATA_HOME/serpantinum/dropshelf/` (default
`~/.local/share/serpantinum/dropshelf/`); clearing the list does **not** delete
these images. Network image imports require `curl` and `file`; pasted image
data requires `base64` and `file`. Image imports have a 12 MiB size limit.
The feature is experimental; drag-and-drop across compositors and concurrent
edits on multiple monitors still require manual verification.

Adapted from [Mustafa2624/serpantinum-plus](https://github.com/Mustafa2624/serpantinum-plus)
(commit `1a4d80b`).

---

## Quickactions Notes and Calculator

The Notes and Calculator tabs are enabled by default and appear after the
existing Quickactions tabs. Toggle them in Settings → General, or set
`quickactions.notesEnabled` / `quickactions.calculatorEnabled` to `false` in
`settings.json`. Pin the panel while editing for a more stable workspace.

Notes supports multiple notes, title/content search, pinning, and a local
preview of headings, bold text, lists, and inline code. Save explicitly using
**Save** or Ctrl+S. The shared store serializes edits across monitors in the
same shell and rejects a stale edit. It writes atomically to
`$QS_STATE_QUICKACTIONS/notes/notes.json` or, by default,
`~/.local/state/serpantinum/quickactions/notes/notes.json` (respecting
`QS_STATE_DIR`). Back up that file if needed. Unsaved drafts are not persisted
across shell restarts; do not edit the file externally while the shell is
running. No note content is sent to a network service.

Calculator supports arithmetic, powers, factorials, percentages (dividing by
100), scientific functions, DEG/RAD angle modes, and the last 12 calculations
in the current tab session. Enter or `=` evaluates the expression, and Copy
uses `wl-copy`. Use explicit multiplication, e.g. `2*pi`, and parentheses for
functions, e.g. `sin(30)`. It does not use JavaScript evaluation of input and
has no network or additional calculator dependency. Unit/currency conversion
and persistent calculation history are not included.

---

## Optional Quickactions IPC shortcuts

The `quickactions` IPC target controls the Quickactions panel on **one monitor**.
The second argument is mandatory: either an exact output name (such as
`DP-1`) or `cursor` to select the monitor currently under the pointer.
An unknown name, missing selector, or missing cursor screen is rejected instead
of operating on a different monitor. `cursor` tracks the pointer, not the
keyboard-focused window. These commands require Quickactions to be enabled in
the general settings and performance mode to be disabled.

```sh
serpantinum ipc call quickactions toggle cursor
serpantinum ipc call quickactions show DP-1
serpantinum ipc call quickactions nextSection DP-1
serpantinum ipc call quickactions expand DP-1
serpantinum ipc call quickactions moveForward DP-1
serpantinum ipc call quickactions hide DP-1
```

Other methods: `previousSection`, `collapse`, and `moveBackward`. `toggle`
and `show` pin the panel until `hide` or another `toggle`. Navigation is
inactive when the panel is closed. Moving changes its position along the screen
perimeter, skipping the edge occupied by the bar. The active tab is preserved
when hiding or moving. All shortcuts are **opt-in**; nothing modifies the
compositor configuration automatically.

Examples to add manually to the appropriate compositor's keybinding file:

```lua
-- Hyprland (compositors/hyprland/config/keybinds.lua)
hl.bind("ALT + Home", hl.dsp.exec_cmd("serpantinum ipc call quickactions toggle cursor"))
hl.bind("ALT + End", hl.dsp.exec_cmd("serpantinum ipc call quickactions nextSection cursor"))
```

```kdl
// Niri (inside the binds { ... } block in config/keybinds.kdl)
Alt+Home { spawn "serpantinum" "ipc" "call" "quickactions" "toggle" "cursor"; }
Alt+End { spawn "serpantinum" "ipc" "call" "quickactions" "nextSection" "cursor"; }
```

```conf
# Sway (compositors/sway/configDir/keybinds)
bindsym Mod1+Home exec serpantinum ipc call quickactions toggle cursor
bindsym Mod1+End exec serpantinum ipc call quickactions nextSection cursor
```

For multi-monitor bindings that must always target a specific output, replace
`cursor` with its exact monitor name. Select keys that do not conflict with
your existing compositor bindings.

---

## Running

To run the shell, launch `serpantinumd start`

---

## Credits

* Original project: [Serpantinum](https://github.com/ilyamiro/serpantinum) by [Illia Miroshnichenko (ilyamiro)](https://github.com/ilyamiro).
* Special thanks to [Mustafa2624](https://github.com/Mustafa2624) for the [serpantinum-plus fork](https://github.com/Mustafa2624/serpantinum-plus), which inspired and provided the basis for the optional Exposé, compact system info, video downloader, Snake, Music and Drop Shelf integrations in this fork. The original authors of third-party components are credited in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) and the relevant feature sections above.
* Special thanks to Darkall44/Qylock for providing a gorgeous material SDDM theme!

<br><br><br>

<div align="center">
  <h3>Thanks to all contributors</h3>
  <br>

  <a href="https://github.com/TheRinder2"><img src="https://avatars.githubusercontent.com/u/48689803?v=4&s=48" width="48" height="48" alt="TheRinder2"></a>
  <a href="https://github.com/bizneskind-droid"><img src="https://avatars.githubusercontent.com/u/245046997?v=4&s=48" width="48" height="48" alt="bizneskind-droid"></a>
  <a href="https://github.com/Pigeon78"><img src="https://avatars.githubusercontent.com/u/151051379?v=4&s=48" width="48" height="48" alt="Pigeon78"></a>
  <a href="https://github.com/Eduarduar"><img src="https://avatars.githubusercontent.com/u/104547727?v=4&s=48" width="48" height="48" alt="Eduarduar"></a>
  <a href="https://github.com/Spinty-dev"><img src="https://avatars.githubusercontent.com/u/123001216?v=4&s=48" width="48" height="48" alt="Spinty-dev"></a>
  <a href="https://github.com/MrDexstor"><img src="https://avatars.githubusercontent.com/u/97257847?v=4&s=48" width="48" height="48" alt="MrDexstor"></a>
  <a href="https://github.com/coloramamoe"><img src="https://avatars.githubusercontent.com/u/117035740?v=4&s=48" width="48" height="48" alt="coloramamoe"></a>
  <a href="https://github.com/Zyxilon"><img src="https://avatars.githubusercontent.com/u/234867627?v=4&s=48" width="48" height="48" alt="Zyxilon"></a>
  <a href="https://github.com/gouthamkrishnap"><img src="https://avatars.githubusercontent.com/u/224089015?v=4&s=48" width="48" height="48" alt="gouthamkrishnap"></a>
  <a href="https://github.com/Stoltembergg"><img src="https://avatars.githubusercontent.com/u/312632452?v=4&s=48" width="48" height="48" alt="Stoltembergg"></a>
  <a href="https://github.com/andckadir"><img src="https://avatars.githubusercontent.com/u/175446585?v=4&s=48" width="48" height="48" alt="andckadir"></a>
  <a href="https://github.com/ArseniiTkachuk"><img src="https://avatars.githubusercontent.com/u/257102547?v=4&s=48" width="48" height="48" alt="ArseniiTkachuk"></a>
  <a href="https://github.com/MCUxDaredevil"><img src="https://avatars.githubusercontent.com/u/59441946?v=4&s=48" width="48" height="48" alt="MCUxDaredevil"></a>
  <a href="https://github.com/MILKv2"><img src="https://avatars.githubusercontent.com/u/142674287?v=4&s=48" width="48" height="48" alt="MILKv2"></a>
  <a href="https://github.com/pedrolourencosilva"><img src="https://avatars.githubusercontent.com/u/184855780?v=4&s=48" width="48" height="48" alt="pedrolourencosilva"></a>
  <a href="https://github.com/Vaspyyy"><img src="https://avatars.githubusercontent.com/u/197029450?v=4&s=48" width="48" height="48" alt="Vaspyyy"></a>
  <a href="https://github.com/Sergi122"><img src="https://avatars.githubusercontent.com/u/171693999?v=4&s=48" width="48" height="48" alt="Sergi122"></a>
  <a href="https://github.com/Syrup5845"><img src="https://avatars.githubusercontent.com/u/310795939?v=4&s=48" width="48" height="48" alt="Syrup5845"></a>
  <a href="https://github.com/forteleaf"><img src="https://avatars.githubusercontent.com/u/14119264?v=4&s=48" width="48" height="48" alt="forteleaf"></a>
  <a href="https://github.com/kranks-uga"><img src="https://avatars.githubusercontent.com/u/179175113?v=4&s=48" width="48" height="48" alt="kranks-uga"></a>
  <a href="https://github.com/zynx-real"><img src="https://avatars.githubusercontent.com/u/320626542?v=4&s=48" width="48" height="48" alt="zynx-real"></a>
</div>

<br><br>

---

## License

Copyright (C) 2026 Illia Miroshnichenko

This project is licensed under the GNU Affero General Public License version 3, or (at your option) any later version. See the [LICENSE.md](LICENSE.md) file for the full license text.


### Application launcher grid

In Settings → Launcher, enable **Application grid** to switch the Applications tab from a list to icon tiles. Set the maximum columns and visible rows, and choose whether to display names. Narrow windows automatically reduce the column count. The existing list remains the default. File, emoji, command and calculator results keep their existing layouts. Up/Down (including Ctrl+K/Ctrl+J) navigate rows; Left/Right navigate when the search is empty, or use Alt+Left/Alt+Right with a query. Enter activates the selected result.

The settings keys are `launcher.appLayout` (`list` or `grid`), `launcher.gridColumns`, `launcher.gridRows`, and `launcher.gridShowNames`.

### Optional native audio processor

The music popup can use [serpantinum-audio](https://github.com/ilyamiro/serpantinum-audio/tree/v0.4.1) instead of EasyEffects for its ten-band equalizer. The existing EasyEffects backend is still the default; The PipeWire mixer, device selection and volume keys are unchanged. Cava remains the default spectrum visualizer.

1. Install the upstream `serpantinum-audio` v0.4.1 binary separately (Nix: the flake exposes the optional `serpantinum-audio` package). Make it available on the shell's `PATH`.
2. Stop EasyEffects and disable its autostart yourself if appropriate. Do not run both processors. The shell checks for a running EasyEffects process but cannot prevent an external service from starting later. No services or personal presets are migrated or removed.
3. Enable **General → Native audio processor** (`general.nativeAudio: true` in settings) and open the music popup. Press **Start** on the equalizer page. This starts the upstream daemon explicitly; opening the popup does not start it. The equalizer reads the daemon settings and sends all ten gains in a single `ctl eq` command when applying a draft or selecting a preset. Other DSP settings are not overwritten.
4. Stop the native daemon with `serpantinum-audio ctl quit` before returning to EasyEffects. Switching the toggle or closing the shell does not stop an independently running daemon. The legacy equalizer refuses to write or activate while the native socket exists (including a stale socket).

The native daemon persists its own settings in `$XDG_STATE_HOME/serpantinum/audio.state` (default `~/.local/state`). Open **DSP** on the equalizer page to change Dynamic EQ, bypass, balance, mono, channel swap and dynamics (Off, Balanced or Night). Each DSP control applies immediately and confirms the resulting engine value; unsaved manual EQ bands are kept as a draft. Manual sliders are disabled while dynamic EQ or bypass is active. The shell does not overwrite the remaining DSP settings. The shell does not silently start EasyEffects if the native binary or daemon fails. The native start/apply adapter requires a private `$XDG_RUNTIME_DIR` and `pgrep`. Real PipeWire routing, Nix build and QML appearance require local acceptance testing.

Enable **General → Native spectrum visualizer** (`general.nativeVisualizer: true`) separately to use the upstream visualizer instead of Cava. It is independent of the DSP daemon, starts only on demand, and falls back to Cava if the native process exits (including a missing binary). The selection is refreshed on the next demand cycle. The native visualizer can remain silent when the frame is unchanged; it does not use the Cava watchdog. Cava is retained as a dependency for fallback.

### Additional bar styles

In the bar module settings, choose **Morph** (animated geometric workspace indicators), **Trace** (connected workspace nodes with an animated travelling highlight), or **Pill** for the clock. The original workspace and clock styles remain the defaults. Both horizontal and lateral bars use the same workspace selection and scrolling logic. The Pill clock uses the configured time format and date visibility; the lateral version stacks conventional time fields and shows the day of the month.

Merge the following keys into `settings.json` if you prefer declarative configuration:

```json
{
  "bar": { "workspacesStyle": "morph", "timeStyle": "pill" },
  "sideBar": { "workspacesStyle": "trace", "timeStyle": "pill" }
}
```

Morph and Trace are shader-free adaptations of the upstream styles and animate only on state changes or hover.
