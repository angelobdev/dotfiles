import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import ".."
import "../components"
import "../services"

// What is playing, with its buttons. A click on the rest of it shows the details: the position, the other players and
// the radio (MediaDetails.qml).
Piece {
    id: root
    readonly property var player: Media.player
    title: player?.trackTitle || player?.identity || I18n.tr("media.title")
    status: player ? player.trackArtist || player.identity : I18n.tr("media.unavailable")
    tooltip: root.player ? [root.title, [root.player.trackArtist, root.player.identity].filter(Boolean).join(" · ")].join("\n") : ""
    hasDetails: true
    onTriggered: detailsRequested()
    implicitHeight: Theme.hit(168)
    radius: Theme.curve(32)
    // The space left goes between the picture, the track and the buttons.
    ColumnLayout {
        anchors {
            fill: parent
            leftMargin: 16
            topMargin: 15
            rightMargin: 14
            bottomMargin: 7
        }
        spacing: 0
        ClippingRectangle {
            Layout.preferredWidth: Theme.hit(44)
            Layout.preferredHeight: Theme.hit(44)
            radius: Theme.curve(12)
            color: Theme.disc
            Icon {
                anchors.centerIn: parent
                width: Theme.hit(22)
                height: width
                visible: cover.status !== Image.Ready
                name: "record"
            }
            Image {
                id: cover
                anchors.fill: parent
                source: root.player?.trackArtUrl ?? ""
                sourceSize: Qt.size(width * 2, height * 2)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
        }
        Item {
            Layout.fillHeight: true
        }
        PieceLabel {
            Layout.fillWidth: true
            title: root.title
            status: root.status
        }
        Item {
            Layout.fillHeight: true
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 0
            component MediaButton: ActionButton {
                compact: true
                iconSize: Theme.hit(24)
                implicitWidth: Theme.hit(44)
                implicitHeight: Theme.hit(44)
                keyboardFocusOnly: true
            }
            MediaButton {
                iconName: "previous"
                tooltip: I18n.tr("media.previous")
                enabled: root.player?.canGoPrevious ?? false
                onClicked: root.player.previous()
            }
            Item {
                Layout.fillWidth: true
            }
            MediaButton {
                iconName: root.player?.isPlaying ? "pause" : "play"
                tooltip: root.player?.isPlaying ? I18n.tr("media.pause") : I18n.tr("media.play")
                enabled: root.player?.canTogglePlaying ?? false
                onClicked: root.player.togglePlaying()
            }
            Item {
                Layout.fillWidth: true
            }
            MediaButton {
                iconName: "next"
                tooltip: I18n.tr("media.next")
                enabled: root.player?.canGoNext ?? false
                onClicked: root.player.next()
            }
        }
    }
}
