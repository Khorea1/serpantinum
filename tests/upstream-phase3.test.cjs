const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { spawn, spawnSync } = require('node:child_process');
const root = path.join(__dirname, '../src/quickshell');
const read = name => fs.readFileSync(path.join(root, name), 'utf8');
function loadModel(name) {
    const ctx = vm.createContext({});
    vm.runInContext(read(name).replace(/^\.pragma library\s*/, ''), ctx);
    return ctx;
}
const plain = value => JSON.parse(JSON.stringify(value));
const sys = loadModel('singletons/info/SysDataModel.js');
const notif = loadModel('notifications/NotificationState.js');
const fetcher = path.join(root, 'watchers/sys_fetcher.sh');

test('SysData accepts complete bounded samples and rejects corrupt records', () => {
    assert.deepEqual(plain(sys.decode('11|45|1.2|55|1024|2048|80|4.2|5.2')), {
        cpu: 11, ramPercent: 45, ramGb: 1.2, temp: 55, netRx: 1024, netTx: 2048, diskPercent: 80, diskGb: 4.2, diskTotalGb: 5.2
    });
    for (const line of ['', '1|2', '101|45|1.2|55|0|0|80|4|5', '1|2|3|4|-1|6|7|8|9', '1|2|NaN|4|5|6|7|8|9', '1|2||4|5|6|7|8|9', '1|2|3|4|Infinity|6|7|8|9']) assert.equal(sys.decode(line), null);
    assert.equal(sys.formatBytes(0.5), '0 B/s');
    assert.equal(sys.formatBytes(1536), '1.5 KB/s');
    assert.equal(sys.formatBytes(1024 ** 4), '1024 GB/s');
    assert.equal(sys.formatBytes(Infinity), '0 B/s');
});

test('counter rates use elapsed time and ignore new/reset/removed interfaces', () => {
    const script = `source "$1"
        prev_total=100; prev_idle=60; prev_cs=1000; cpu_total=200; cpu_idle=130; now_cs=1250
        prev_rx=([eth0]=1000 [wlan0]=3000 [eth1]=7000); prev_tx=([eth0]=1000 [wlan0]=3000 [eth1]=7000)
        declare -A current_rx=([eth0]=3500 [wlan0]=4 [eth2]=99999999) current_tx=([eth0]=1500 [wlan0]=3001 [eth2]=99999999)
        compute_rates; echo "$CPU_USAGE $RX_RATE $TX_RATE"
        remember_counters; now_cs=1250; compute_rates; echo "$CPU_USAGE $RX_RATE $TX_RATE"`;
    const result = spawnSync('bash', ['-c', script, 'test', fetcher], { encoding: 'utf8' });
    assert.equal(result.status, 0, result.stderr);
    assert.equal(result.stdout.trim(), '30 1000 200\n0 0 0');
});

test('fetcher returns a valid one-shot sample without cache state', () => {
    const result = spawnSync('bash', [fetcher], { encoding: 'utf8', timeout: 5000 });
    assert.equal(result.status, 0, result.stderr);
    assert.ok(sys.decode(result.stdout));
    assert.equal(spawnSync('bash', [fetcher, '--stream', '0']).status, 2);
});

test('one fetcher process emits multiple complete samples and terminates', async () => {
    const child = spawn('bash', [fetcher, '--stream', '0.2']);
    const samples = [];
    let buffer = '';
    try {
        await new Promise((resolve, reject) => {
            const timeout = setTimeout(() => reject(new Error('stream timed out')), 5000);
            child.on('error', error => { clearTimeout(timeout); reject(error); });
            child.on('exit', () => { clearTimeout(timeout); if (samples.length < 3) reject(new Error('stream exited early')); });
            child.stdout.on('data', chunk => {
                buffer += chunk;
                const lines = buffer.split('\n'); buffer = lines.pop();
                samples.push(...lines.map(sys.decode));
                if (samples.length >= 3) { clearTimeout(timeout); resolve(); }
            });
        });
        assert.ok(samples.every(Boolean));
        assert.equal(child.exitCode, null);
    } finally {
        if (child.exitCode === null && child.signalCode === null) {
            await new Promise(resolve => { child.once('exit', resolve); child.kill(); });
        }
    }
});

test('grouped model isolates critical cards and omits live objects', () => {
    const circular = {}; circular.notif = circular;
    const rows = [
        { uid: 1, groupKey: 'app', appName: 'App', urgency: 1, read: false, summary: 'first', timestamp: 9, notif: circular },
        { uid: 2, groupKey: 'app', appName: 'App', urgency: 1, read: true, summary: 'latest', timestamp: 10 },
        { uid: 3, groupKey: 'app', appName: 'App', urgency: 2, read: false },
        { uid: 4, groupKey: '__proto__', urgency: 1, read: false }
    ];
    const groups = plain(notif.groups(rows));
    assert.equal(groups.length, 3);
    assert.equal(groups[0].count, 2);
    assert.equal(groups[0].unreadCount, 1);
    assert.equal(groups[0].latestSummary, 'latest');
    assert.equal(groups[0].items[0].notif, undefined);
    assert.equal(groups[1].groupKey, 'app_crit_3');
});

test('persisted UIDs cannot invoke or dismiss a different notification after reload', () => {
    const rows = [{ uid: 1, historyId: 'new-1' }, { uid: 2, historyId: 'new-2' }];
    assert.equal(notif.matchingLiveUid({ uid: 1, id: 'old-1' }, rows), null);
    assert.equal(notif.matchingLiveUid({ uid: 1, id: 'new-1' }, rows), 1);
    assert.equal(notif.matchingLiveUid({ uid: 2, id: 'new-1' }, rows), null);
});

// Evaluate the real lifecycle functions against an in-memory ListModel analogue.
function managerContext() {
    const model = rows => ({ rows, get count() { return this.rows.length; }, get(i) { return this.rows[i]; },
        remove(i, n) { this.rows.splice(i, n); }, clear() { this.rows.length = 0; },
        insert(i, row) { this.rows.splice(i, 0, row); }, move(from, to) { this.rows.splice(to, 0, this.rows.splice(from, 1)[0]); },
        set(i, row) { this.rows[i] = row; }, setProperty(i, key, value) { this.rows[i][key] = value; } });
    const c = vm.createContext({ State: notif, historyModel: model([]), popupsModel: model([]), groupedHistoryModel: model([]),
        liveNotifs: {}, historyList: [], _isBatchUpdating: false, notificationGroups: [], saveHistory() {} });
    const source = read('notifications/NotificationManager.qml');
    for (const name of ['_allowedInDnd', 'liveRows', 'removePopupRow', 'forgetLive', 'removePopup', 'dismissNotification', 'dismissAllPopups', 'liveForHistory', 'rebuildGroups', 'clearNotifications', 'dismissGroup', 'markHistoryAsRead', 'markAsRead', 'markGroupRead']) {
        const fn = source.match(new RegExp(`    function ${name}\\([^\\n]+\\n[\\s\\S]*?\\n    }`));
        assert.ok(fn, name);
        vm.runInContext(fn[0], c);
    }
    return c;
}

test('DND allows critical notifications by default unless explicitly disabled', () => {
    const c = managerContext();
    c.Config = { getSetting: () => ({ dnd: true }) };
    assert.equal(c._allowedInDnd(2, false), true);
    assert.equal(c._allowedInDnd(1, false), false);
    c.Config.getSetting = () => ({ dndAllowCritical: false });
    assert.equal(c._allowedInDnd(2, false), false);
    assert.equal(c._allowedInDnd(1, true), true);
});

test('popup expiration retains actionable center entry; explicit dismissal closes it', () => {
    const c = managerContext();
    let closed = 0;
    c.liveNotifs[1] = { dismiss() { closed++; } };
    c.historyModel.rows.push({ uid: 1, historyId: 'a', appName: 'App', urgency: 1, read: false });
    c.historyList.push({ uid: 1, id: 'a', read: false });
    c.popupsModel.rows.push({ uid: 1 });
    c.removePopup(1);
    assert.equal(c.popupsModel.count, 0);
    assert.equal(c.historyModel.count, 1);
    assert.equal(closed, 0);
    assert.equal(c.liveForHistory({ uid: 1, id: 'a' }), c.liveNotifs[1]);
    c.markAsRead(1);
    assert.equal(c.historyList[0].read, true);
    assert.equal(c.groupedHistoryModel.get(0).unreadCount, 0);
    c.dismissNotification(1);
    assert.equal(closed, 1);
    assert.equal(c.historyModel.count, 0);
    assert.equal(c.groupedHistoryModel.count, 0);
    assert.equal(c.liveForHistory({ uid: 1, id: 'a' }), null);
});

test('dismissing popups preserves center entries but releases popup-only notifications', () => {
    const c = managerContext();
    let closed = [];
    c.liveNotifs[1] = { dismiss() { closed.push(1); } };
    c.liveNotifs[2] = { dismiss() { closed.push(2); } };
    c.historyModel.rows.push({ uid: 1, historyId: 'a', appName: 'App', urgency: 1, read: false });
    c.popupsModel.rows.push({ uid: 1 }, { uid: 2 });
    c.dismissAllPopups();
    assert.equal(c.popupsModel.count, 0);
    assert.deepEqual(closed, [2]);
    assert.ok(c.liveNotifs[1]);
    c.clearNotifications();
    assert.deepEqual(closed, [2, 1]);
    assert.equal(c.historyModel.count, 0);
});
