import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import "../../"
import "NotesModel.js" as Model

Item {
    id: root
    property int requestedLayoutTemplate: 1
    property string safeActiveEdge: typeof activeEdge !== "undefined" ? activeEdge : "left"
    function s(v) { return typeof scaleFunc === "function" ? scaleFunc(v) : v; }
    readonly property bool horizontal: safeActiveEdge === "top" || safeActiveEdge === "bottom"
    property real preferredWidth: horizontal ? s(440) : s(420)
    property real preferredExtraLength: horizontal ? s(420) : s(440)
    readonly property bool hasInputFocus: search.activeFocus || titleInput.activeFocus || bodyInput.activeFocus
    property var interceptedShortcuts: hasInputFocus ? ["Return", "Enter", "Left", "Right", "Up", "Down"] : []
    property bool editing: false
    property var original: null
    property string noteId: ""
    property bool pinned: false
    property bool preview: false
    property bool confirmDelete: false
    property bool confirmDiscard: false
    property bool saving: false
    readonly property bool dirty: editing && (!original || titleInput.text !== original.title || bodyInput.text !== original.content || pinned !== original.pinned)
    readonly property var visibleNotes: Model.sorted(NotesStore.notes, search.text)

    function openNote(note) {
        original = note;
        noteId = note ? note.id : String(Date.now()) + "-" + Math.random().toString(36).slice(2);
        titleInput.text = note ? note.title : "";
        bodyInput.text = note ? note.content : "";
        pinned = note ? note.pinned : false;
        preview = false;
        confirmDelete = false;
        confirmDiscard = false;
        editing = true;
        titleInput.forceActiveFocus();
    }
    function save() {
        if (!editing || saving || NotesStore.busy || !dirty) return;
        if (!titleInput.text.trim() && !bodyInput.text.trim()) return;
        if (bodyInput.text.length > 100000) return;
        saving = true;
        if (!NotesStore.update(original, {id: noteId, title: titleInput.text, content: bodyInput.text, pinned: pinned, updatedAt: Date.now()})) saving = false;
    }
    function closeEditor() {
        if (saving) return;
        if (dirty && !confirmDiscard) { confirmDiscard = true; return; }
        editing = false;
        confirmDiscard = false;
        confirmDelete = false;
        search.forceActiveFocus();
    }
    function removeNote() {
        if (!original || saving || NotesStore.busy) return;
        if (!confirmDelete) { confirmDelete = true; return; }
        saving = true;
        if (!NotesStore.update(original, null)) saving = false;
    }
    Connections {
        target: NotesStore
        function onCompleted(id, success) {
            if (!root.saving || id !== root.noteId) return;
            root.saving = false;
            if (!success) return;
            const updated = NotesStore.notes.find(n => n.id === id);
            if (!updated) { root.editing = false; return; }
            root.original = updated;
            root.confirmDelete = false;
            root.confirmDiscard = false;
        }
    }

    Item {
        anchors.centerIn: parent
        width: root.horizontal ? parent.height : parent.width
        height: root.horizontal ? parent.width : parent.height
        rotation: root.safeActiveEdge === "right" ? 180 : root.safeActiveEdge === "bottom" ? 90 : root.safeActiveEdge === "top" ? -90 : 0
        ColumnLayout {
            anchors.fill: parent
            anchors.margins: root.s(10)
            spacing: root.s(6)
            RowLayout {
                Layout.fillWidth: true
                Text { Layout.fillWidth: true; text: I18n.t("quickactions.tabs.notes"); color: ThemeBackend.text; font.family: ThemeBackend.fontFamily; font.bold: true; font.pixelSize: root.s(16) }
                Button { focusPolicy: Qt.NoFocus; visible: !root.editing; text: I18n.t("quickactions.notes.new"); enabled: NotesStore.ready && !NotesStore.busy; onClicked: root.openNote(null) }
                Button { focusPolicy: Qt.NoFocus; visible: root.editing; text: root.confirmDiscard ? I18n.t("quickactions.notes.discard") : I18n.t("quickactions.notes.back"); enabled: !root.saving; onClicked: root.closeEditor() }
            }
            Text {
                Layout.fillWidth: true
                visible: (root.editing && bodyInput.text.length > 100000) || NotesStore.errorCode !== "" || !NotesStore.ready || NotesStore.busy
                text: root.editing && bodyInput.text.length > 100000 ? I18n.t("quickactions.notes.too_long") : NotesStore.errorCode ? I18n.t("quickactions.notes." + NotesStore.errorCode) : NotesStore.busy ? I18n.t("quickactions.notes.saving") : I18n.t("quickactions.notes.loading")
                color: NotesStore.errorCode || (root.editing && bodyInput.text.length > 100000) ? ThemeBackend.red : ThemeBackend.subtext0
                wrapMode: Text.WordWrap
            }
            TextField {
                id: search
                visible: !root.editing
                Layout.fillWidth: true
                placeholderText: I18n.t("quickactions.notes.search")
                color: ThemeBackend.text
                selectByMouse: true
                background: Rectangle { color: ThemeBackend.surface0; radius: ThemeBackend.borderRadius }
            }
            ListView {
                visible: !root.editing
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: root.s(3)
                clip: true
                model: root.visibleNotes
                delegate: ItemDelegate {
                    id: noteRow
                    focusPolicy: Qt.NoFocus
                    required property var modelData
                    width: ListView.view.width
                    height: root.s(52)
                    enabled: NotesStore.ready && !NotesStore.busy
                    contentItem: Column {
                        spacing: root.s(2)
                        Text { width: parent.width; text: (noteRow.modelData.pinned ? "★ " : "") + (noteRow.modelData.title || I18n.t("quickactions.notes.untitled")); textFormat: Text.PlainText; color: ThemeBackend.text; font.bold: true; elide: Text.ElideRight }
                        Text { width: parent.width; text: noteRow.modelData.content.replace(/\s+/g, " ").slice(0, 180); textFormat: Text.PlainText; color: ThemeBackend.subtext0; elide: Text.ElideRight }
                    }
                    background: Rectangle { color: noteRow.hovered ? ThemeBackend.surface1 : ThemeBackend.surface0; radius: ThemeBackend.borderRadius }
                    onClicked: root.openNote(modelData)
                }
            }
            TextField {
                id: titleInput
                visible: root.editing
                enabled: !root.saving
                Layout.fillWidth: true
                maximumLength: 200
                placeholderText: I18n.t("quickactions.notes.title")
                color: ThemeBackend.text
                selectByMouse: true
                background: Rectangle { color: ThemeBackend.surface0; radius: ThemeBackend.borderRadius }
                onTextEdited: root.confirmDiscard = false
            }
            ScrollView {
                id: editorScroll
                visible: root.editing && !root.preview
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                TextArea {
                    id: bodyInput
                    enabled: !root.saving
                    placeholderText: I18n.t("quickactions.notes.content")
                    color: ThemeBackend.text
                    font.family: ThemeBackend.fontFamily
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    selectByMouse: true
                    background: Rectangle { color: ThemeBackend.surface0; radius: ThemeBackend.borderRadius }
                    onTextChanged: root.confirmDiscard = false
                }
            }
            ScrollView {
                id: previewScroll
                visible: root.editing && root.preview
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                contentWidth: availableWidth
                Text {
                    width: previewScroll.availableWidth
                    text: root.preview ? Model.preview(bodyInput.text) : ""
                    textFormat: Text.RichText
                    wrapMode: Text.Wrap
                    color: ThemeBackend.text
                    font.family: ThemeBackend.fontFamily
                }
            }
            RowLayout {
                visible: root.editing
                Layout.fillWidth: true
                Button { focusPolicy: Qt.NoFocus; text: root.pinned ? "★" : "☆"; enabled: !root.saving; onClicked: { root.pinned = !root.pinned; root.confirmDiscard = false; } }
                Button { focusPolicy: Qt.NoFocus; text: I18n.t(root.preview ? "quickactions.notes.edit" : "quickactions.notes.preview"); onClicked: root.preview = !root.preview }
                Item { Layout.fillWidth: true }
                Button { focusPolicy: Qt.NoFocus; text: I18n.t(root.confirmDelete ? "quickactions.notes.confirm_delete" : "quickactions.notes.delete"); visible: root.original !== null; enabled: !root.saving && !NotesStore.busy; onClicked: root.removeNote() }
                Button { focusPolicy: Qt.NoFocus; text: I18n.t("quickactions.notes.save"); enabled: root.dirty && !root.saving && NotesStore.ready && !NotesStore.busy && bodyInput.text.length <= 100000; onClicked: root.save() }
            }
        }
    }
    Shortcut { sequence: "Ctrl+S"; enabled: root.visible && root.editing; onActivated: root.save() }
}
