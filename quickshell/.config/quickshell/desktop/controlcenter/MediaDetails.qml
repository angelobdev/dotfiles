import QtQuick
import QtQuick.Layouts
import ".."
import "../components"
import "../services"

// Where the track is, the player the piece above controls, and the radio.
DetailsPiece {
    id: root
    readonly property var player: Media.player
    title: player?.identity ?? I18n.tr("media.title")
    property real position: 0
    function updatePosition() {
        if (!seek.pressed)
            position = player?.positionSupported ? Math.max(0, player.position) : 0;
    }
    function time(seconds) {
        const s = Math.max(0, Math.floor(seconds || 0));
        return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0");
    }
    onPlayerChanged: updatePosition()
    Connections {
        target: root.player
        function onPositionChanged() {
            root.updatePosition();
        }
        function onTrackChanged() {
            root.updatePosition();
        }
    }
    Timer {
        interval: 500
        repeat: true
        running: root.expanded && ShellState.panel === "controls" && !!root.player?.isPlaying
        onTriggered: root.updatePosition()
    }
    ControlSlider {
        id: seek
        Layout.fillWidth: true
        visible: !!root.player?.lengthSupported && root.player.length > 0
        enabled: !!root.player?.canSeek && !!root.player?.positionSupported
        to: Math.max(1, root.player?.length ?? 1)
        value: root.position
        Accessible.name: I18n.tr("media.position")
        onMoved: root.position = value
        onPressedChanged: if (!pressed && enabled && root.player)
            root.player.position = value
        Keys.onReleased: event => {
            if (enabled && root.player && [Qt.Key_Left, Qt.Key_Right, Qt.Key_Home, Qt.Key_End].includes(event.key))
                root.player.position = value;
        }
    }
    Text {
        visible: seek.visible
        text: root.time(root.position) + " / " + root.time(root.player?.length)
        color: Theme.muted
        font.pixelSize: Theme.textSize(10)
    }
    ColumnLayout {
        visible: Media.players.length > 1
        Layout.fillWidth: true
        Repeater {
            model: Media.players
            ActionButton {
                required property var modelData
                Layout.fillWidth: true
                alignLeft: true
                text: modelData.identity
                highlighted: root.player === modelData
                tone: "state"
                onClicked: Media.select(modelData.dbusName)
            }
        }
    }
    ActionButton {
        visible: Installed.has("radio")
        outlined: true
        iconName: "hotspot"
        iconSize: 16
        text: I18n.tr("radio.title")
        font.pixelSize: Theme.textSize(12)
        onClicked: ShellState.toggle("radio")
    }
}
