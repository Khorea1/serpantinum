pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"
import "../../widgets"
import "../../singletons/system/PresetLayout.js" as PresetLayout

Item {
    id: root
    property bool enabled: false
    property bool loaded: false
    property bool modified: false
    readonly property bool fingerprintSupported: false
    readonly property real screenW: Quickshell.screens.length ? Quickshell.screens[0].width : 1920
    readonly property real screenH: Quickshell.screens.length ? Quickshell.screens[0].height : 1080
    property real refW: 1920
    property real refH: 1080
    property real panelX: -1
    property real panelY: -1
    property real panelW: 1280
    property real panelH: 566
    property real panelOpacity: 1
    property var screenItems: []
    property var panelItems: []
    property int revision: 0
    readonly property string filePath: Caching.stateDir + "/lockscreen/layout.json"

    Component.onCompleted: CommunityPresets.lockscreenBackend = root

    function modelFor(scope) { return scope === "panel" ? panelItems : screenItems; }
    function modelToJson(model) { return JSON.parse(JSON.stringify(model)); }
    function number(value, fallback, min, max) {
        return Math.max(min, Math.min(max, typeof value === "number" && isFinite(value) ? value : fallback));
    }
    function supported(type) {
        if (["clock", "avatar", "user", "lockstatus", "password", "fingerprint", "keyboard", "battery", "notifications"].indexOf(type) >= 0) return true;
        return type.indexOf("widget:") === 0 && Object.prototype.hasOwnProperty.call(WidgetRegistry.types, type.slice(7));
    }
    function cleanList(list, w, h, panel) {
        let out = [];
        if (!Array.isArray(list)) return out;
        for (let i = 0; i < list.length && out.length < 40; i++) {
            let entry = list[i];
            if (!entry || typeof entry.itype !== "string" || !supported(entry.itype)) continue;
            if (entry.itype === "password" && (!panel || out.some(e => e.itype === "password"))) continue;
            let e = JSON.parse(JSON.stringify(entry));
            e.ix = number(e.ix, 0, 0, w);
            e.iy = number(e.iy, 0, 0, h);
            e.iw = number(e.iw, 0, 0, w);
            e.ih = number(e.ih, 0, 0, h);
            e.iopacity = number(e.iopacity, 1, 0, 1);
            e.irotation = number(e.irotation, 0, -360, 360);
            e.iimage = typeof e.iimage === "string" && e.iimage.charAt(0) === "/" ? e.iimage : "";
            if (e.itype === "password") {
                e.iw = Math.min(w, Math.max(160, e.iw || 380));
                e.ih = Math.min(h, Math.max(44, e.ih || 44));
                e.iopacity = 1;
                e.irotation = 0;
            }
            if (e.iw > 0 && e.ih > 0) {
                e.ix = Math.min(e.ix, w - e.iw);
                e.iy = Math.min(e.iy, h - e.ih);
            }
            out.push(e);
        }
        return out;
    }
    function applyData(data) {
        if (!data || data.version !== 3 || typeof data.panel !== "object" || !data.panel) return false;
        let ref = data.ref || {};
        root.refW = number(ref.w, screenW, 320, 16384);
        root.refH = number(ref.h, screenH, 320, 16384);
        root.panelW = number(data.panel.w, 1280, 240, root.refW);
        root.panelH = number(data.panel.h, 566, 160, root.refH);
        root.panelX = number(data.panel.x, -1, -1, root.refW - root.panelW);
        root.panelY = number(data.panel.y, -1, -1, root.refH - root.panelH);
        root.panelOpacity = number(data.panel.opacity, 1, 0, 1);
        root.screenItems = cleanList(data.screen, root.refW, root.refH, false);
        let items = cleanList(data.items, root.panelW, root.panelH, true);
        if (!items.some(e => e.itype === "password")) {
            items.push({ itype: "password", ix: Math.max(0, (panelW - 380) / 2), iy: panelH - 64, iw: Math.min(380, panelW), ih: 44, iopacity: 1, irotation: 0, iimage: "" });
        }
        root.panelItems = items;
        root.enabled = true;
        root.modified = true;
        root.revision++;
        return true;
    }
    function setReference(w, h) {
        if (!enabled || w <= 0 || h <= 0 || (w === refW && h === refH)) return;
        let fitted = PresetLayout.fitLockscreen(toData(), { width: refW, height: refH }, { width: w, height: h });
        applyData({ version: 3, ref: { w: w, h: h }, panel: Object.assign({ opacity: panelOpacity }, fitted.panel), screen: fitted.screen, items: fitted.items });
    }
    function toData() {
        if (!enabled) return null;
        return { version: 3, ref: { w: refW, h: refH }, panel: { x: panelX, y: panelY, w: panelW, h: panelH, opacity: panelOpacity }, screen: modelToJson(screenItems), items: modelToJson(panelItems) };
    }
    function reset() {
        enabled = false;
        modified = true;
        screenItems = [];
        panelItems = [];
        revision++;
    }
    function saveNow() {
        if (saveProc.running) { saveAgain = true; return; }
        saveProc.command = ["bash", "-c", "umask 077; mkdir -p \"$(dirname \"$1\")\" && printf '%s' \"$2\" > \"$1.part\" && mv -- \"$1.part\" \"$1\"", "_", filePath, JSON.stringify(toData())];
        saveProc.running = true;
    }
    property bool saveAgain: false
    Process {
        id: saveProc
        onExited: exitCode => {
            if (exitCode !== 0) console.warn("Could not save community lock layout");
            if (root.saveAgain) { root.saveAgain = false; root.saveNow(); }
        }
    }
    FileView {
        path: root.filePath
        printErrors: false
        onLoaded: {
            if (!root.modified) {
                try { root.applyData(JSON.parse(text())); }
                catch (e) { console.warn("Invalid community lock layout"); }
            }
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }
}
