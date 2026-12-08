// Based on the upstream calculator's token-based evaluation model (2.6.3).
// Never evaluate user input as JavaScript.
function evaluate(expression, angleMode) {
    const source = String(expression).replace(/[−–]/g, "-").replace(/[×·]/g, "*").replace(/÷/g, "/").replace(/,/g, ".");
    if (source.length > 512) throw new Error("syntax");
    const tokens = [];
    let rest = source.trim();
    while (rest) {
        const match = /^(?:(\d+(?:\.\d*)?|\.\d+)(?:[eE][+-]?\d+)?|[a-zA-Z]+|[π√∛+\-*/^()%!])/.exec(rest);
        if (!match) throw new Error("syntax");
        tokens.push(match[0]);
        rest = rest.slice(match[0].length).trimStart();
    }
    let pos = 0;
    const peek = () => tokens[pos];
    const take = (value) => peek() === value ? (++pos, true) : false;
    const finite = (value) => {
        if (!Number.isFinite(value)) throw new Error("domain");
        return value;
    };
    const angle = angleMode === "deg" ? Math.PI / 180 : 1;
    const snap = x => Math.abs(x) < 1e-15 ? 0 : x;
    const functions = {
        sin: x => snap(Math.sin(x * angle)), cos: x => snap(Math.cos(x * angle)),
        tan: x => { if (snap(Math.cos(x * angle)) === 0) throw new Error("domain"); return snap(Math.sin(x * angle)) / Math.cos(x * angle); },
        asin: x => Math.asin(x) / angle, acos: x => Math.acos(x) / angle, atan: x => Math.atan(x) / angle,
        sinh: Math.sinh, cosh: Math.cosh, tanh: Math.tanh,
        ln: Math.log, log: Math.log10, sqrt: Math.sqrt, cbrt: Math.cbrt, abs: Math.abs, exp: Math.exp
    };
    function primary() {
        if (take("(")) {
            const value = sum();
            if (!take(")")) throw new Error("syntax");
            return value;
        }
        const token = tokens[pos++];
        if (token === undefined) throw new Error("syntax");
        if (/^[\d.]/.test(token)) return finite(Number(token));
        const name = token === "√" ? "sqrt" : token === "∛" ? "cbrt" : token.toLowerCase();
        if (name === "pi" || name === "π") return Math.PI;
        if (name === "e") return Math.E;
        if (!Object.prototype.hasOwnProperty.call(functions, name) || !take("(")) throw new Error("syntax");
        const argument = sum();
        if (!take(")")) throw new Error("syntax");
        return finite(functions[name](argument));
    }
    function postfix() {
        let value = primary();
        while (true) {
            if (take("%")) value /= 100;
            else if (take("!")) {
                if (value < 0 || value > 170 || !Number.isInteger(value)) throw new Error("domain");
                let result = 1;
                for (let n = 2; n <= value; n++) result *= n;
                value = result;
            } else return value;
        }
    }
    function power() {
        const base = postfix();
        return take("^") ? finite(Math.pow(base, unary())) : base;
    }
    function unary() {
        if (take("-")) return -unary();
        if (take("+")) return unary();
        return power();
    }
    function product() {
        let value = unary();
        while (true) {
            if (take("*")) value = finite(value * unary());
            else if (take("/")) {
                const denominator = unary();
                if (denominator === 0) throw new Error("div0");
                value = finite(value / denominator);
            } else return value;
        }
    }
    function sum() {
        let value = product();
        while (true) {
            if (take("+")) value = finite(value + product());
            else if (take("-")) value = finite(value - product());
            else return value;
        }
    }
    const value = sum();
    if (pos !== tokens.length) throw new Error("syntax");
    return finite(value);
}

function format(value) {
    return String(Number(value.toPrecision(12)));
}
