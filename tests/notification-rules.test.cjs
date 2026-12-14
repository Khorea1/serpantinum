const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const root = path.resolve(__dirname, '..');
const ctx = vm.createContext({});
vm.runInContext(
    fs.readFileSync(path.join(root, 'src/quickshell/notifications/NotificationRules.js'), 'utf8')
        .replace(/^\.pragma library\s*/, ''),
    ctx);
const rules = ctx;
const plain = value => JSON.parse(JSON.stringify(value));
const info = { appName: 'Mail', desktopEntry: 'mail.desktop', summary: 'Invoice ready', body: 'Pay now' };

test('catastrophic regex shapes are rejected before evaluation', () => {
    for (const pattern of [
        '(a+)+$', '(a*)*$', '([a-z]+)*$', '(a|aa)+$', '((a)+)+$',
        '(foo|bar)+', '(a)\\1', 'a(?=b)', 'a(?<=b)', 'x'.repeat(201)
    ]) {
        assert.equal(rules.isSafeRegex(pattern), false, pattern);
        assert.equal(rules.matches(
            { field: 'summary', matchType: 'regex', pattern, action: 'ignore' },
            { ...info, summary: 'a'.repeat(40) + '!' }), false, pattern);
    }
});

test('ordinary regex, contains and exact rules still match', () => {
    assert.equal(rules.isSafeRegex('^invoice (ready|paid)$'), true);
    assert.equal(rules.isSafeRegex('[a-z]+@[a-z]+\\.[a-z]+'), true);
    assert.equal(rules.matches({ field: 'summary', matchType: 'regex', pattern: '^invoice' }, info), true);
    assert.equal(rules.matches({ field: 'appName', matchType: 'exact', pattern: 'mail' }, info), true);
    assert.equal(rules.matches({ field: 'body', matchType: 'contains', pattern: 'PAY' }, info), true);
    assert.equal(rules.matches({ field: 'body', matchType: 'contains', pattern: 'later' }, info), false);
    assert.equal(rules.matches({ enabled: false, field: 'body', pattern: 'pay' }, info), false);
});

test('evaluate applies first matching action, bypass and urgency', () => {
    const policy = plain(rules.evaluate([
        { field: 'appName', pattern: 'mail', action: 'mute', urgency: 'low' },
        { field: 'appName', pattern: 'mail', action: 'ignore', bypassDnd: true }
    ], info, 1));
    assert.deepEqual(policy, {
        drop: false, disablePopup: true, hideFromCenter: false,
        disableHistory: false, bypassDnd: true, urgency: 0
    });
    assert.equal(plain(rules.evaluate('not-an-array', info, 2)).urgency, 2);
    assert.equal(plain(rules.evaluate([{ pattern: 'x', action: 'ignore' }], info, 1)).drop, false);
});

test('rule count and tested value are bounded', () => {
    const many = Array.from({ length: 150 }, () => ({ field: 'appName', pattern: 'mail', action: 'ignore' }));
    assert.equal(plain(rules.evaluate(many, info, 1)).drop, true);
    const beyond = Array.from({ length: 100 }, () => ({ field: 'appName', pattern: 'nope', action: 'ignore' }));
    beyond.push({ field: 'appName', pattern: 'mail', action: 'ignore' });
    assert.equal(plain(rules.evaluate(beyond, info, 1)).drop, false);
    assert.equal(rules.matches(
        { field: 'summary', matchType: 'contains', pattern: 'needle' },
        { ...info, summary: 'x'.repeat(2000) + 'needle' }), false);
});
