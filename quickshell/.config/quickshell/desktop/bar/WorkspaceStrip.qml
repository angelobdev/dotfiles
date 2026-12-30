pragma ComponentBehavior: Bound
import QtQuick
import "../components"
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import ".."
import "../services"
import "WorkspaceModel.js" as WorkspaceModel

RowLayout {
    id: root
    required property var workspaces
    required property int activeId
    // The id of a workspace opened by scrolling past the last pill; -1 opens none.
    property int newId: -1
    property bool scrollEnabled: true
    // Workspace id (a string) -> "scrolling" or "floating"; tiling ones are left out.
    property var layouts: ({})
    property real accumulated: 0
    property bool pixelGesture: false
    signal activated(int id)
    // The swipe between two workspaces that the pills follow, { from, to, part }, or null; held before it changes them,
    // and let go before it ends, so that nothing jumps.
    property var swipe: null
    property bool held: false
    // A workspace this swipe opens: its pill grows with it.
    property int fresh: -1
    readonly property var pills: WorkspaceModel.withSwipe(workspaces, swipe)
    spacing: 0
    function follow(from, to, part) {
        held = true;
        if (swipe?.to !== to)
            fresh = workspaces.some(w => w.id === to) ? -1 : to;
        swipe = {
            from: from,
            to: to,
            part: part
        };
    }
    function release() {
        held = false;
        fresh = -1;
        swipe = null;
    }
    function mix(from, to, part) {
        return Qt.rgba(from.r + (to.r - from.r) * part, from.g + (to.g - from.g) * part, from.b + (to.b - from.b) * part, from.a + (to.a - from.a) * part);
    }
    function scroll(angle, pixels) {
        if (!scrollEnabled || workspaces.length === 0)
            return;
        const usePixels = pixels !== 0;
        const delta = usePixels ? pixels : angle;
        if (!delta)
            return;
        if (pixelGesture !== usePixels || accumulated * delta < 0)
            accumulated = 0;
        pixelGesture = usePixels;
        accumulated += delta;
        reset.restart();
        const threshold = usePixels ? 30 : 120;
        const steps = Math.trunc(accumulated / threshold);
        if (!steps)
            return;
        accumulated -= steps * threshold;
        const next = WorkspaceModel.scrollTarget(workspaces, activeId, -steps, newId);
        if (next >= 0)
            activated(next);
    }
    Timer {
        id: reset
        interval: 200
        onTriggered: root.accumulated = 0
    }
    WheelHandler {
        target: null
        enabled: root.scrollEnabled
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            root.scroll(event.angleDelta.y, event.pixelDelta.y);
            event.accepted = true;
        }
    }
    Repeater {
        // Reuse pills by workspace id so updates do not rebuild them (and width animations run).
        model: ScriptModel {
            values: root.pills
            objectProp: "id"
        }
        Button {
            id: workspace
            required property var modelData
            readonly property bool active: root.activeId === modelData.id
            // How much it is the focused one: everything drawn follows it.
            property real share: WorkspaceModel.share(modelData.id, root.activeId, root.swipe)
            Behavior on share {
                enabled: !root.held
                NumberAnimation {
                    duration: Theme.motionFast
                }
            }
            property real presence: root.fresh === modelData.id ? share : 1
            Behavior on presence {
                enabled: !root.held
                NumberAnimation {
                    duration: Theme.motionFast
                }
            }
            readonly property color restColor: modelData.urgent ? Theme.danger : BarStyle.muted
            // A click would leave keyboard focus behind, and with it the focus background.
            focusPolicy: Qt.NoFocus
            implicitWidth: Theme.hit(28) * presence + (Theme.hit(46) - Theme.hit(28)) * share
            implicitHeight: Theme.hit(28)
            readonly property string layout: root.layouts[String(modelData.id)] ?? ""
            Accessible.name: I18n.tr("workspaces.accessibleName", [modelData.id])
            HintTooltip {
                target: workspace
                hovered: workspace.hovered
                // The focused one says its layout, which a click on it changes.
                text: {
                    const count = I18n.plural("workspaces.windowCount.one", "workspaces.windowCount.other", workspace.modelData.count, [workspace.modelData.id]);
                    return workspace.active ? count + "\n" + I18n.tr("workspaces.layoutHint", [I18n.tr(Osd.layoutKey(workspace.layout))]) : count;
                }
            }
            background: Rectangle {
                radius: Theme.corner(10)
                color: workspace.hovered || workspace.activeFocus ? Theme.raised : "transparent"
            }
            contentItem: Item {
                // Not tiling: the glyph of its layout on the pill of the focused workspace.
                Icon {
                    visible: workspace.share > 0 && workspace.layout !== ""
                    opacity: workspace.share
                    name: workspace.layout === "scrolling" ? "split" : "window"
                    color: BarStyle.halo
                    anchors.centerIn: parent
                    width: 10
                    height: 10
                    z: 1
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: 8 * workspace.presence + 20 * workspace.share
                    height: 8
                    radius: 4
                    visible: !Config.workspaceNumbers
                    color: root.mix(workspace.restColor, BarStyle.accent, workspace.share)
                }
                // With numbers on, the active pill becomes a taller badge and the others the bare number.
                Rectangle {
                    anchors.centerIn: parent
                    width: 28 * workspace.share
                    height: Theme.textSize(11) + 6
                    radius: height / 2
                    visible: Config.workspaceNumbers
                    color: BarStyle.accent
                }
                Text {
                    anchors.centerIn: parent
                    visible: Config.workspaceNumbers
                    text: workspace.modelData.id
                    font.pixelSize: Theme.textSize(11)
                    font.bold: workspace.share > 0.5
                    opacity: workspace.presence
                    // The active number sits on the accent pill, so it takes the other bar text colour.
                    color: root.mix(workspace.restColor, BarStyle.halo, workspace.share)
                }
            }
            onClicked: root.activated(modelData.id)
        }
    }
}
