pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"

Item {
    id: root

    readonly property string i18nDir: Caching.serpantinumDir + "/assets/languages"
    property string currentLang: systemLanguage()
    property var translations: ({})
    property bool isReady: false

    signal languageChanged()

    onCurrentLangChanged: {
        if (root.isReady) root.languageChanged();
    }

    Connections {
        target: Config
        function onSettingsLoaded() {
            let gen = Config.getSetting("general", {});
            let lang = (gen && gen.language) ? gen.language : root.systemLanguage();
            if (lang !== root.currentLang) {
                root.currentLang = lang;
            }
        }
    }

    Process {
        id: i18nLoader
        command: [
            "bash",
            "-c",
            `jq -n 'reduce inputs as $i ( {}; . + { ($i | input_filename | split("/") | last | rtrimstr(".json")): $i } )' "$1"/*.json`,
            "serpantinum-i18n", root.i18nDir
        ]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    let txt = this.text.trim();
                    if (txt && txt.length > 0) {
                        root.translations = JSON.parse(txt);
                    } else {
                        root.translations = {};
                    }
                } catch (e) {
                    root.translations = {};
                }
                // Never announce readiness before the English fallback has loaded.
                root.isReady = !!root.translations && !!root.translations.en
                    && typeof root.translations.en === "object"
                    && !Array.isArray(root.translations.en)
                    && Object.keys(root.translations.en).length > 0;
                if (root.isReady) root.languageChanged();
                else console.warn("I18n: could not load the English fallback");
            }
        }
    }

    function systemLanguage() {
        let lang = Qt.locale().name.split("_")[0].toLowerCase();
        // Ukrainian ships as ua.json, not the ISO 639-1 "uk"
        return lang === "uk" ? "ua" : lang;
    }

    function resolveKey(lang, key) {
        if (!root.translations || !root.translations[lang]) return null;

        let parts = key.split('.');
        let current = root.translations[lang];

        for (let i = 0; i < parts.length; i++) {
            if (current === null || current === undefined || current[parts[i]] === undefined) {
                return null;
            }
            current = current[parts[i]];
        }

        return typeof current === "string" ? current : null;
    }

    function t(key, args) {
        let fallback = typeof args === "string" ? args : key;
        if (!root.isReady) return fallback;

        let text = resolveKey(root.currentLang, key);
        if (text === null && root.currentLang !== "en") {
            text = resolveKey("en", key);
        }

        if (text === null) return fallback;

        if (args && typeof args === "object") {
            // Substitute literal values without treating them as replacement patterns.
            text = text.replace(/\{([^{}]+)\}/g, (match, name) =>
                Object.prototype.hasOwnProperty.call(args, name) ? String(args[name]) : match);
        }

        return text;
    }

    Component.onCompleted: {
        let gen = Config.getSetting("general", {});
        if (gen && gen.language) {
            root.currentLang = gen.language;
        }
    }
}
