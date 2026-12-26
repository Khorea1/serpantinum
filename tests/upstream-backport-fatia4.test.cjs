const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const os = require("node:os");
const { spawnSync } = require("node:child_process");

const root = path.join(__dirname, "..");
const read = name => fs.readFileSync(path.join(root, name), "utf8");

test("localized XDG picture/video dirs drive wallpaper defaults", () => {
    const caching = read("src/quickshell/singletons/system/Caching.qml");
    assert.match(caching, /xdgPicturesDir: xdgUserDir\("PICTURES", "Pictures"\)/);
    assert.match(caching, /user-dirs\.dirs/);
    for (const name of ["src/quickshell/guide/theme/ThemeTab.qml",
        "src/quickshell/wallpaper/WallpaperPicker.qml"]) {
        assert.match(read(name), /Caching\.xdgPicturesDir \+ "\/Wallpapers"/, name);
        assert.doesNotMatch(read(name), /HOME"\) \+ "\/Pictures\/Wallpapers"/, name);
    }
});

test("installer installs wallpapers into the saved dir", () => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), "deploy-wp-"));
    try {
        fs.mkdirSync(path.join(dir, ".config/serpantinum"), { recursive: true });
        fs.writeFileSync(path.join(dir, ".config/user-dirs.dirs"),
            'XDG_PICTURES_DIR="$HOME/Imagens"\n');
        const run = () => spawnSync("bash", ["-c",
            'source "$1/install/modules/deploy.sh"; get_wallpaper_dir', "_", root],
            { encoding: "utf8", env: { ...process.env, HOME: dir, XDG_CONFIG_HOME: path.join(dir, ".config"), XDG_PICTURES_DIR: "" } });
        assert.equal(run().stdout.trim(), path.join(dir, "Imagens/Wallpapers"));
        fs.writeFileSync(path.join(dir, ".config/serpantinum/settings.json"),
            JSON.stringify({ wallpaperDir: path.join(dir, "custom") }));
        assert.equal(run().stdout.trim(), path.join(dir, "custom"));
        fs.writeFileSync(path.join(dir, ".config/serpantinum/settings.json"), "not json");
        assert.equal(run().stdout.trim(), path.join(dir, "Imagens/Wallpapers"));
    } finally {
        fs.rmSync(dir, { recursive: true, force: true });
    }
    assert.doesNotMatch(read("install/modules/deploy.sh"),
        /cp "\$(file|pic)" "\$wallpaper_dir\/" 2>\/dev\/null \|\| true/);
});


test("installer uses active XDG config and explicit pictures override", () => {
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), "deploy-xdg-wp-"));
    try {
        const legacy = path.join(dir, ".config");
        const config = path.join(dir, "active config");
        fs.mkdirSync(legacy);
        fs.mkdirSync(path.join(config, "serpantinum"), { recursive: true });
        fs.writeFileSync(path.join(legacy, "user-dirs.dirs"),
            'XDG_PICTURES_DIR="$HOME/Legacy"\n');
        fs.writeFileSync(path.join(config, "user-dirs.dirs"),
            'XDG_PICTURES_DIR="$HOME/Imagens"\n');
        const run = (pictures = "") => {
            const result = spawnSync("bash", ["-c",
                'source "$1/install/modules/deploy.sh"; get_wallpaper_dir', "_", root],
                { encoding: "utf8", env: { ...process.env, HOME: dir,
                    XDG_CONFIG_HOME: config, XDG_PICTURES_DIR: pictures } });
            assert.equal(result.status, 0, result.stderr);
            return result.stdout.trim();
        };
        assert.equal(run(), path.join(dir, "Imagens/Wallpapers"));
        fs.writeFileSync(path.join(config, "user-dirs.dirs"),
            'XDG_PICTURES_DIR="$HOME/Imagens=2026"\n');
        assert.equal(run(), path.join(dir, "Imagens=2026/Wallpapers"));
        assert.equal(run(path.join(dir, "Explicit")), path.join(dir, "Explicit/Wallpapers"));
        assert.equal(run(dir), path.join(dir, "Pictures/Wallpapers"));
        // Caching.qml also expands ${HOME} and tolerates spaces around "=".
        fs.writeFileSync(path.join(config, "user-dirs.dirs"),
            '  XDG_PICTURES_DIR = "${HOME}/Imagens" \n');
        assert.equal(run(), path.join(dir, "Imagens/Wallpapers"));
        assert.equal(run(dir + "//"), path.join(dir, "Pictures/Wallpapers"));
        assert.equal(run("/"), path.join(dir, "Pictures/Wallpapers"));
        fs.writeFileSync(path.join(config, "serpantinum/settings.json"),
            JSON.stringify({ wallpaperDir: path.join(dir, "custom") }));
        assert.equal(run(path.join(dir, "Explicit")), path.join(dir, "custom"));
    } finally {
        fs.rmSync(dir, { recursive: true, force: true });
    }
});

test("matugen reruns only when the theme signature changes", () => {
    const source = read("src/quickshell/singletons/theme/ThemeBackend.qml");
    assert.match(source, /_lastThemeSignature/);
    assert.match(source, /if \(themeChanged && typeof Matugen/);
});

test("DDG fetch retries through safe_fetch only", () => {
    const source = read("src/scripts/wallpaper/get_ddg_links.py");
    assert.match(source, /safe_fetch\.fetch\(/);
    assert.match(source, /except \(safe_fetch\.UnsafeUrlError, safe_fetch\.FetchError\):/);
    assert.doesNotMatch(source, /urllib\.request\.urlopen|http\.client\.HTTP/);
});

test("remaining consumers use localized XDG dirs", () => {
    assert.match(read("src/quickshell/reusables/inputs/ImagePicker.qml"),
        /Caching\.xdgPicturesDir/);
    assert.match(read("src/quickshell/reusables/inputs/ImagePicker.qml"),
        /Caching\.xdgVideosDir/);
    assert.match(read("src/quickshell/wallpaper/WallpaperCarousel.qml"),
        /Caching\.xdgPicturesDir \+ "\/Wallpapers"/);
    for (const name of ["src/quickshell/reusables/inputs/Dropdown.qml",
        "src/quickshell/launcher/Launcher.qml",
        "src/quickshell/popouts/DesktopMenu.qml"]) {
        assert.match(read(name), /Caching\.xdgPicturesDir/, name);
    }
    assert.doesNotMatch(read("src/quickshell/popouts/DesktopMenu.qml"),
        /STATE_FILE='" \+ stateFile/);
});
