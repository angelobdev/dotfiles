import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import ".."
import "../components"
import "../services"
import "NotificationDeck.js" as NotificationDeck

Overlay {
    id: root
    // Decks are grouped as in the popups; those opened with the button under their newest entry.
    property var openStacks: ShellState.recall("notifications/openStacks", [])
    onOpenStacksChanged: ShellState.remember("notifications/openStacks", openStacks)
    readonly property var stacks: NotificationDeck.collapse(Notices.entries, openStacks)
    // The ages on the cards count to this; it moves only while the center is open.
    property real now: Date.now()
    property bool confirmClear: false
    readonly property bool empty: Notices.entries.length === 0
    // Esc cancels the question to clear the list before it closes the panel (components/Overlay.qml).
    function goBack() {
        if (!confirmClear)
            return false;
        cancelClear();
        return true;
    }
    function cancelClear() {
        confirmClear = false;
        clearButton.forceActiveFocus();
    }
    panelName: "notifications"
    // With the shadow.
    pullHeight: card.y + card.height + 24
    onOpened: confirmClear = false
    // Cleared here or closed one by one by their apps: nothing is left to ask about.
    onEmptyChanged: if (empty && confirmClear) {
        confirmClear = false;
        contentItem.forceActiveFocus();
    }
    Timer {
        interval: 30000
        repeat: true
        running: root.open
        triggeredOnStart: true
        onTriggered: root.now = Date.now()
    }
    SidePanelCard {
        id: card
        scrollsUnder: true
        title: I18n.tr("notifications.title")
        actions: [
            HeaderButton {
                iconName: Notices.quiet ? "bell-off" : "bell"
                tooltip: I18n.tr("notifications.doNotDisturb")
                highlighted: Notices.quiet
                tone: "state"
                onClicked: Notices.setQuiet(!Notices.quiet)
            },
            HeaderButton {
                id: clearButton
                iconName: "trash"
                tooltip: I18n.tr("notifications.clearAll")
                enabled: !root.empty
                onClicked: {
                    if (root.confirmClear) {
                        root.cancelClear();
                        return;
                    }
                    root.confirmClear = true;
                    Qt.callLater(() => cancel.forceActiveFocus());
                }
            }
        ]
        height: Math.min(600, parent.height - Theme.panelClearance)
        ColumnLayout {
            anchors.fill: parent
            spacing: 14
            RowLayout {
                visible: root.confirmClear
                Layout.fillWidth: true
                Layout.topMargin: card.covered
                Text {
                    text: I18n.tr("notifications.confirmClear")
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.textSize(13)
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                }
                ActionButton {
                    text: I18n.tr("common.delete")
                    destructive: true
                    onClicked: Notices.clear()
                }
                ActionButton {
                    id: cancel
                    outlined: true
                    text: I18n.tr("common.cancel")
                    Accessible.description: I18n.tr("notifications.confirmClear")
                    onClicked: root.cancelClear()
                }
            }
            ListView {
                id: list
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true
                spacing: 10
                // Room for the header of the panel, which the list scrolls under; the question takes it when it shows.
                header: Item {
                    width: 1
                    height: root.confirmClear ? 0 : card.covered
                }
                footer: Item {
                    width: 1
                    height: card.padding
                }
                // Every entry is built, not only those near the view (50 at most, Notices.historyLimit): Tab goes through
                // the entries that exist, and in the order they were made.
                cacheBuffer: 100000
                // Live notifications and the archive kept across shell restarts.
                model: ScriptModel {
                    values: root.stacks.entries
                    objectProp: "id"
                }
                add: Transition {
                    NumberAnimation {
                        property: "opacity"
                        from: 0
                        to: 1
                        duration: Theme.motionNormal
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.easeOut
                    }
                    NumberAnimation {
                        property: "scale"
                        from: 0.96
                        to: 1
                        duration: Theme.motionNormal
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.easeOut
                    }
                }
                remove: Transition {
                    NumberAnimation {
                        property: "x"
                        to: 64
                        duration: Theme.motionFast
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.easeIn
                    }
                    NumberAnimation {
                        property: "opacity"
                        to: 0
                        duration: Theme.motionFast
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.easeIn
                    }
                }
                displaced: Transition {
                    NumberAnimation {
                        properties: "x,y"
                        duration: Theme.motionNormal
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Theme.easeOut
                    }
                }
                delegate: Notice {
                    required property var modelData
                    readonly property string stackKey: root.stacks.keys[modelData?.id] ?? ""
                    width: list.width
                    notification: modelData
                    now: root.now
                    stackCount: root.stacks.counts[modelData?.id] ?? 1
                    stackOpen: stackCount > 1 && root.openStacks.includes(stackKey)
                    onStackToggled: root.openStacks = stackOpen ? root.openStacks.filter(key => key !== stackKey) : root.openStacks.concat(stackKey)
                }
                ScrollBar.vertical: ScrollBar {}
                Text {
                    anchors.centerIn: parent
                    text: I18n.tr("notifications.empty")
                    visible: list.count === 0
                    color: Theme.muted
                }
            }
        }
    }
}
