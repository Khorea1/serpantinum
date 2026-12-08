// Upstream-compatible style identifiers, with the fork's classic appearance as fallback.
var styles = ["classic", "material", "christmas"];
var types = ["default", "screenshot", "weather", "update"];

function normalize(value) {
    return styles.indexOf(value) >= 0 ? value : "classic";
}

function key(type) {
    return (types.indexOf(type) >= 0 ? type : "default") + "Style";
}

function resolve(settings, type) {
    return normalize(settings && settings[key(type)]);
}

function metrics(value) {
    switch (normalize(value)) {
    case "material": return { radius: 16, padding: 12, iconRadius: 10, iconSize: 36 };
    case "christmas": return { radius: 12, padding: 14, iconRadius: 8, iconSize: 34 };
    default: return { radius: 0, padding: 7, iconRadius: 0, iconSize: 32 };
    }
}

// Update popups use the default face in this fork; keep its behavior, but
// share the update appearance with the specialized history face.
function defaultType(appName) {
    var app = typeof appName === "string" ? appName.toLowerCase().trim() : "";
    return ["update", "updater", "serpantinum updater"].indexOf(app) >= 0 ? "update" : "default";
}
