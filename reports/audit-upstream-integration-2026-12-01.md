# Upstream integration: acceptance gate

Scope: selective backports through v10 and the consolidated audit. Fork baseline `e100932`, pinned upstream `82c9fbd` (2.6.3). Not a full upstream merge.

## Verification

```sh
bash tests/run-integration.sh --offline
bash tests/run-integration.sh --runtime
```

The second command also runs six offscreen suites and requires `qs`. Offscreen fixtures do not establish Wayland integration. Do not run the installer as a test. For live testing, use a disposable session or backed-up configuration, stop the existing shell through its normal lifecycle and start the checkout with `SERPANTINUM_DIR="$PWD/src" bin/serpantinumd`. This affects the desktop; avoid two shells managing the same session state.

## Live acceptance matrix (pending)

| Area | Exercise | Pass condition |
|---|---|---|
| Startup/reload | Start checkout, reload repeatedly | No QML load errors, crashes or accumulating processes |
| Niri/focus | Two outputs, empty focused workspace, window move, hotplug | Correct focused output and per-output occupancy |
| Selectors | Launcher, clipboard, symbols, window picker; Ctrl+H/L, Alt+H/L | Original navigation, categories and text entry; correct output |
| Screenshot | Region/quick/full/all/window/pick-window; mixed scale; cancel, copy, save, edit, recording | Correct pixels, matching ScreenshotCaptured event and output; cancel does not publish |
| Quickactions | Per-monitor IPC, optional Snake/Drop Shelf/Music, fullscreen hover | No cross-monitor closure or data loss; isolated mpv processes |
| Notifications | Filters, duplicate alerts, popup timeout then action, DND/snooze/exceptions, reload | Live actions remain valid; no reused-ID action or duplicate alerts |
| SysData | AC/battery, show/hide, interface change, suspend | Valid metrics, no synthetic network spike on local backend or orphan watcher |
| Core opt-in | Real v0.8.1 feed, kill watcher, missing binary | Valid samples, local fallback; shared daemon stays running |
| Panels | Performance mode, rapid open/close, volume tab then idle >45s | No stale activation; volume tab restored; other state retained |
| Surface registry | Horizontal/vertical bar, dock autohide, tray, side music, hotplug | Original geometry/input regions, no stale references |
| Matugen | External config present/absent, static/image, rapid selection, special paths | Latest valid palette, external config preserved |
| Wallpaper | QML image/video, awww success/failure, switch backend, clear/restore, two outputs | Correct visible surface and per-monitor state; no stale snapshot |
| App themes | Disabled then Kitty/Foot/Fuzzel opt-in | Only managed snippets; personal configs unchanged; includes work |
| Audio/gamma | Existing Cava, audio controls and night light | Existing backends unchanged; do not activate new Rust services yet |

Record versions of Quickshell, Qt, Niri, Matugen and optional binaries with results. Record skips explicitly. Compare resource consumption only under equivalent workloads.

## Release gates

- Offline tests and cumulative delivery verification pass.
- Offscreen and live acceptance pass before merging. Keep `serp-p8j` open until then.
- Obtain a complete pinned upstream snapshot for remaining architectural comparison. Do not describe these selective changes as full 2.6.3 compatibility.
- Rust audio/gamma, full AppTheming, SurfaceRegistry shapes and remaining ShellRouter work remain deferred. No automatic installation or merge to master.
