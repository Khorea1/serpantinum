import QtQuick
import "../../../"
import "WorkspaceGeometry.js" as Geometry

// Both orientations consume the fork's existing workspace model and callbacks.
Item {
    id: root
    property var widget: null
    property bool vertical: false
    property bool trace: false

    function s(value) { return widget ? widget.s(value) : value; }
    readonly property real slotSize: s(widget && widget.isCompact ? 19 : 22)
    readonly property real gap: s(trace ? 6 : 4)
    readonly property real railThickness: s(3)
    readonly property var shownIndices: Geometry.shownIndices(widget ? widget.workspaceCount : 0,
        function(index) { return typeof widget.isShown !== "function" || widget.isShown(index); })
    readonly property real extent: Geometry.length(shownIndices.length, slotSize, gap)
    readonly property real activeCenter: Geometry.center(shownIndices, widget ? widget.activeIndex : -1, slotSize, gap)
    readonly property bool activeValid: activeCenter >= 0
    readonly property color accent: ThemeBackend.mauve

    implicitWidth: vertical ? slotSize : extent
    implicitHeight: vertical ? extent : slotSize

    // Two edges move at different speeds, so the highlight stretches only on a transition.
    property real beamFront: Math.max(0, activeCenter)
    property real beamBack: Math.max(0, activeCenter)
    readonly property var beamSpan: Geometry.beam(beamFront, beamBack, extent)
    Behavior on beamFront {
        enabled: root.trace && root.activeValid && root.visible
        NumberAnimation { duration: 160; easing.type: Easing.OutCubic }
    }
    Behavior on beamBack {
        enabled: root.trace && root.activeValid && root.visible
        NumberAnimation { duration: 380; easing.type: Easing.OutCubic }
    }

    Item {
        id: track
        anchors.centerIn: parent
        width: root.implicitWidth
        height: root.implicitHeight

        Rectangle {
            visible: root.trace && root.shownIndices.length > 1
            x: root.vertical ? (track.width - width) / 2 : root.slotSize / 2
            y: root.vertical ? root.slotSize / 2 : (track.height - height) / 2
            width: root.vertical ? root.railThickness : Math.max(0, root.extent - root.slotSize)
            height: root.vertical ? Math.max(0, root.extent - root.slotSize) : root.railThickness
            radius: root.railThickness / 2
            color: ThemeBackend.surface2
        }
        Rectangle {
            visible: root.trace && root.activeValid && root.beamSpan.length > 0.5
            x: root.vertical ? (track.width - width) / 2 : root.beamSpan.start
            y: root.vertical ? root.beamSpan.start : (track.height - height) / 2
            width: root.vertical ? root.railThickness : root.beamSpan.length
            height: root.vertical ? root.beamSpan.length : root.railThickness
            radius: root.railThickness / 2
            color: root.accent
        }
        Grid {
            anchors.centerIn: parent
            columns: root.vertical ? 1 : Math.max(1, root.shownIndices.length)
            spacing: root.gap

            // The outer workspace face attaches its stable ListModel to this repeater.
            Repeater {
                model: widget ? widget.workspaceCount : 0
                delegate: Item {
                    id: slot
                    required property int index
                    readonly property bool active: widget ? index === widget.activeIndex : false
                    readonly property bool occupied: widget ? widget.isOccupied(index) : false
                    visible: root.shownIndices.indexOf(index) !== -1
                    width: root.slotSize
                    height: root.slotSize

                    Rectangle {
                        anchors.centerIn: parent
                        width: root.slotSize * (slot.active ? 0.86 : slot.occupied ? 0.68 : 0.48)
                        height: root.trace ? width : width * (slot.active ? 0.84 : 1)
                        radius: root.trace ? (slot.active ? width * 0.3 : width / 2)
                            : (slot.active ? height * 0.35 : slot.occupied ? width * 0.18 : width / 2)
                        rotation: !root.trace && slot.occupied && !slot.active && slot.index % 2 === 0 ? 45 : 0
                        color: slot.active ? root.accent : slot.occupied ? ThemeBackend.surface2 : ThemeBackend.surface0
                        border.width: slot.active || slot.occupied ? 0 : Math.max(1, root.s(1))
                        border.color: ThemeBackend.surface2
                        scale: hit.pressed ? 0.85 : hit.containsMouse ? 1.08 : 1
                        Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                        Behavior on height { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
                        Behavior on radius { NumberAnimation { duration: 220 } }
                        Behavior on rotation { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 200 } }
                        Behavior on scale { NumberAnimation { duration: 150 } }
                    }
                    MouseArea {
                        id: hit
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (widget) widget.focusWorkspace(slot.index)
                    }
                }
            }
        }
    }
}
