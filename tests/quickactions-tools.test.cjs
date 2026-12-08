const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const root = path.join(__dirname, '../src/quickshell');
function load(file) {
    const ctx = vm.createContext({});
    vm.runInContext(fs.readFileSync(path.join(root, 'quickactions/actions', file), 'utf8'), ctx);
    return ctx;
}
const calc = load('CalculatorEngine.js');
const notes = load('NotesModel.js');
const json = x => JSON.parse(JSON.stringify(x));

test('arithmetic precedence, unary minus, right associative power and scientific notation', () => {
    for (const [expr, expected] of [['2+3*4', 14], ['(2+3)*4', 20], ['-2^2', -4], ['2^3^2', 512], ['2^-3', .125], ['1e-3+2E-3', .003], ['5×6÷3', 10], ['10%', .1], ['5!', 120], ['2,5+1', 3.5]])
        assert.equal(calc.evaluate(expr, 'deg'), expected, expr);
});
test('scientific functions, angle mode and stable formatting', () => {
    assert.ok(Math.abs(calc.evaluate('sin(30)', 'deg') - .5) < 1e-12);
    assert.ok(Math.abs(calc.evaluate('sin(pi/2)', 'rad') - 1) < 1e-12);
    assert.equal(calc.evaluate('sqrt(9)+log(100)', 'rad'), 5);
    assert.equal(calc.evaluate('asin(1)', 'deg'), 90);
    assert.equal(calc.format(calc.evaluate('0.1+0.2', 'deg')), '0.3');
});
test('invalid input, code execution attempts and non-finite results rejected', () => {
    for (const expr of ['', '1+', '(2+3', '2 3', '1/0', 'sqrt(-1)', 'tan(90)', '171!', '(-1)!', '1e999', 'constructor(1)', 'Math.sin(1)', '1;quit()', '1'.repeat(513)])
        assert.throws(() => calc.evaluate(expr, 'deg'), /syntax|domain|div0/, expr);
});
const a = {id: 'a', title: 'First', content: 'Alpha', pinned: false, updatedAt: 1};
const b = {id: 'b', title: 'Second', content: 'Beta', pinned: true, updatedAt: 2};
test('notes state validates schema and duplicate IDs without destructive fallback', () => {
    assert.deepEqual(json(notes.parse(JSON.stringify([a, b]))), [a, b]);
    for (const invalid of ['{', '{}', '[null]', JSON.stringify([a, a]), JSON.stringify([{...a, content: 1}])]) assert.throws(() => notes.parse(invalid));
});
test('notes create, update, remove and reject stale changes from another screen', () => {
    const first = notes.change([], null, a);
    const second = notes.change(first, null, b);
    const changed = {...a, content: 'new', updatedAt: 3};
    const third = notes.change(second, a, changed);
    assert.throws(() => notes.change(third, a, {...a, content: 'stale'}), /conflict/);
    assert.throws(() => notes.change(third, a, null), /conflict/);
    assert.deepEqual(json(notes.change(third, changed, null)), [b]);
    assert.deepEqual(json(first), [a]);
});
test('notes search and pin ordering, preview does not inject HTML or remote images', () => {
    assert.deepEqual(json(notes.sorted([a,b], '')), [b,a]);
    assert.deepEqual(json(notes.sorted([a,b], 'ALPHA')), [a]);
    const html = notes.preview('# Heading\n**bold**\n<img src="https://example.com">\n`code`');
    assert.match(html, /<b>Heading<\/b>/);
    assert.match(html, /<b>bold<\/b>/);
    assert.match(html, /&lt;img/);
    assert.doesNotMatch(html, /<img/);
});
test('new Quickactions components and their translation keys are registered', () => {
    const floating = fs.readFileSync(path.join(root, 'quickactions/Floating.qml'), 'utf8');
    assert.ok(floating.indexOf('id: "music"') < floating.indexOf('id: "notes"'));
    assert.match(floating, /notesEnabled.*!== false/s);
    for (const lang of ['en','pt']) {
        const translations = JSON.parse(fs.readFileSync(path.join(root, '../assets/languages', lang+'.json')));
        for (const name of ['notes','calculator']) {
            assert.ok(translations.quickactions.tabs[name]);
            assert.ok(translations.guide.general.quickactions[name].title);
        }
    }
});
