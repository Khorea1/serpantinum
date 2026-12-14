.pragma library

// Notification policy rules come from the user's own settings, but a rule
// pattern is still untrusted input for the JS regex engine: a catastrophic
// pattern such as (a+)+$ against a long summary would hang the shell's UI
// thread. Patterns are therefore length-capped, screened for the classic
// exponential shapes (quantified groups that themselves contain a quantifier
// or an alternation, backreferences, lookarounds), and only ever tested
// against a bounded prefix of the field value. A rejected pattern simply
// never matches; contains/exact rules are unaffected.

var MAX_PATTERN_LENGTH = 200;
var MAX_VALUE_LENGTH = 1024;
var MAX_RULES = 100;

function _quantifierAt(pattern, i) {
    var c = pattern.charAt(i);
    if (c === "*" || c === "+") return { length: 1, repeating: true };
    if (c === "?") return { length: 1, repeating: false };
    if (c === "{") {
        var match = /^\{(\d+)(,(\d*))?\}/.exec(pattern.slice(i));
        if (!match) return null;
        var repeating = match[2] !== undefined && (match[3] === "" || parseInt(match[3], 10) > 1);
        return { length: match[0].length, repeating: repeating };
    }
    return null;
}

function isSafeRegex(pattern) {
    if (typeof pattern !== "string" || pattern.length === 0 || pattern.length > MAX_PATTERN_LENGTH)
        return false;
    // Backreferences and lookarounds have no legitimate use in a
    // notification filter and are the usual ReDoS ingredients.
    if (/\\[1-9]|\(\?<?[=!]/.test(pattern)) return false;

    var stack = [{ quantifier: false, alternation: false }];
    var inClass = false;
    for (var i = 0; i < pattern.length; i++) {
        var c = pattern.charAt(i);
        if (c === "\\") { i++; continue; }
        if (inClass) {
            if (c === "]") inClass = false;
            continue;
        }
        if (c === "[") { inClass = true; continue; }
        if (c === "(") {
            stack.push({ quantifier: false, alternation: false });
            // Skip group prefixes: (?: (?<name> (?P<name> (?flags: (?flags)
            var rest = pattern.slice(i + 1);
            var prefix = /^\?(?::|<[A-Za-z_][A-Za-z0-9_]*>|P<[A-Za-z_][A-Za-z0-9_]*>|[A-Za-z-]*[:)])/.exec(rest);
            if (prefix) i += prefix[0].length;
            continue;
        }
        if (c === "|") {
            stack[stack.length - 1].alternation = true;
            continue;
        }
        if (c === ")") {
            if (stack.length <= 1) return false;
            var group = stack.pop();
            var quantifier = _quantifierAt(pattern, i + 1);
            if (quantifier && quantifier.repeating && (group.quantifier || group.alternation))
                return false;
            if (group.quantifier || group.alternation) {
                stack[stack.length - 1].quantifier = true;
            }
            continue;
        }
        var q = _quantifierAt(pattern, i);
        if (q) {
            stack[stack.length - 1].quantifier = true;
            i += q.length - 1;
        }
    }
    return stack.length === 1 && !inClass;
}

function fieldValue(field, info) {
    switch ((field || "").toString()) {
        case "desktopEntry": return info.desktopEntry;
        case "summary":     return info.summary;
        case "body":        return info.body;
        case "appName":
        default:            return info.appName;
    }
}

function coerceUrgency(value, fallbackUrgency) {
    if (typeof value === "number" && value >= 0 && value <= 2) return value;
    var mapped = (value || "default").toString().toLowerCase();
    switch (mapped) {
        case "low":      return 0;
        case "normal":   return 1;
        case "critical": return 2;
        default:         return fallbackUrgency;
    }
}

function matches(rule, info) {
    if (!rule || typeof rule !== "object") return false;
    if (rule.enabled === false) return false;
    var pattern = (rule.pattern || "").toString();
    if (!pattern.trim() || pattern.length > MAX_PATTERN_LENGTH) return false;
    var value = (fieldValue(rule.field, info) || "").toString().slice(0, MAX_VALUE_LENGTH);
    var matchType = (rule.matchType || "contains").toString().toLowerCase();
    if (matchType === "exact")
        return value.toLowerCase() === pattern.toLowerCase();
    if (matchType === "regex") {
        if (!isSafeRegex(pattern)) return false;
        try { return new RegExp(pattern, "i").test(value); }
        catch (e) { return false; }
    }
    return value.toLowerCase().indexOf(pattern.toLowerCase()) !== -1;
}

function evaluate(rules, info, baseUrgency) {
    var policy = {
        "drop": false, "disablePopup": false, "hideFromCenter": false,
        "disableHistory": false, "bypassDnd": false, "urgency": baseUrgency
    };
    if (!Array.isArray(rules)) return policy;
    var bounded = rules.slice(0, MAX_RULES);
    policy.bypassDnd = bounded.some(function(rule) {
        return rule && rule.bypassDnd === true && matches(rule, info);
    });
    for (var i = 0; i < bounded.length; i++) {
        var rule = bounded[i];
        if (!matches(rule, info)) continue;
        var action = (rule.action || "default").toString().toLowerCase();
        switch (action) {
            case "ignore":     policy.drop = true; break;
            case "mute":       policy.disablePopup = true; break;
            case "popup_only": policy.hideFromCenter = true; policy.disableHistory = true; break;
            case "no_history": policy.disableHistory = true; break;
        }
        policy.urgency = coerceUrgency(rule.urgency, policy.urgency);
        return policy;
    }
    return policy;
}
