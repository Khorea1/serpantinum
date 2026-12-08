pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"
import "../../quickactions/actions/NotesModel.js" as Model

Item {
    id: root
    readonly property string directory: (Quickshell.env("QS_STATE_QUICKACTIONS") || Caching.stateDir + "/quickactions") + "/notes"
    property bool ready: false
    property bool directoryReady: false
    property bool busy: false
    property string errorCode: ""
    property var notes: []
    property var pending: null
    signal completed(string noteId, bool success)

    Component.onCompleted: prepare.running = true
    Process {
        id: prepare
        command: ["mkdir", "-p", "-m", "700", "--", root.directory]
        onExited: code => {
            if (code === 0) root.directoryReady = true;
            else root.errorCode = "load_error";
        }
    }

    FileView {
        id: store
        path: root.directoryReady ? root.directory + "/notes.json" : ""
        preload: true
        atomicWrites: true
        watchChanges: false
        printErrors: false
        onLoaded: {
            if (root.ready) return;
            try {
                root.notes = Model.parse(text());
                root.ready = true;
            } catch (e) { root.errorCode = "load_error"; }
        }
        onLoadFailed: error => {
            if (root.ready) return;
            if (error === FileViewError.FileNotFound && root.directoryReady) root.ready = true;
            else if (root.directoryReady) root.errorCode = "load_error";
        }
        onSaved: root.finish(true)
        onSaveFailed: root.finish(false)
    }

    function update(original, replacement) {
        if (!ready || busy) return false;
        let next;
        try { next = Model.change(notes, original, replacement); }
        catch (e) { errorCode = "conflict"; return false; }
        pending = { notes: next, id: replacement ? replacement.id : original.id };
        busy = true;
        errorCode = "";
        store.setText(JSON.stringify(next) + "\n");
        return true;
    }

    function finish(success) {
        if (!pending) return;
        const id = pending.id;
        if (success) notes = pending.notes;
        else errorCode = "save_error";
        pending = null;
        busy = false;
        completed(id, success);
    }
}
