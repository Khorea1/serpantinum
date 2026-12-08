pragma Singleton
import QtQuick
import Quickshell
import "AppMatcherInternal.js" as Model

QtObject {
    readonly property var index: Model.buildIndex(DesktopEntries.applications.values)

    function normalizeKey(value) { return Model.normalizeKey(value); }
    function canonicalId(value) { return Model.canonicalId(value); }
    function resolve(appId) { return Model.resolve(index, appId); }
    function entry(id) { return index.entries[resolve(id)] || null; }
}
