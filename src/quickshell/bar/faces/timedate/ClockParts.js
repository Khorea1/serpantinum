// Keep the configured clock format. Stack conventional colon-separated time
// on a narrow vertical bar, including seconds and AM/PM when present.
function verticalParts(value) {
    const text = String(value || "").trim();
    if (!text) return [];
    const match = /^([0-9]+):([0-9]+)(?::([0-9]+))?(?:\s+(.+))?$/.exec(text);
    if (!match) return [text];
    return match.slice(1).filter(part => part !== undefined && part !== "");
}

function darkInk(red, green, blue) {
    const linear = c => c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4);
    return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue) > 0.179;
}
