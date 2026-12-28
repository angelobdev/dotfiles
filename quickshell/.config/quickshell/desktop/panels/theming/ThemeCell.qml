import QtQuick
import Quickshell.Widgets
import "../.."
import "../../components"
import "../../services"
import "../../components/FileUrl.js" as FileUrl

// A theme of the theme page: a mock-up of its surfaces, accent and colours, with its name below.
Item {
    id: root
    // An entry of Theming.themeItems.
    required property var modelData
    required property bool focused
    property real previewWidth: 197
    signal chosen
    readonly property bool dynamicCard: modelData.dynamic === true
    readonly property bool unavailable: dynamicCard && !Theming.dynamic.available
    readonly property bool active: modelData.id === Theming.current
    // Before its first generation the dynamic card draws its mock-up in the current colours.
    readonly property var preview: modelData.preview ?? {
        bg: Theme.panelBody,
        base: Theme.panelCard,
        raised: Theme.panelControl,
        border: Theme.panelLine,
        fg: Theme.text,
        muted: Theme.muted,
        accent: Theme.accent,
        accentFg: Theme.accentText,
        ansi: []
    }
    Accessible.role: Accessible.Button
    Accessible.name: name.text + (active ? ", " + I18n.tr("theming.current") : "")
    // Beneath the content, so buttons on it take their own clicks.
    MouseArea {
        id: mouse
        width: root.previewWidth
        height: name.y + name.height
        hoverEnabled: true
        enabled: !root.unavailable
        onClicked: root.chosen()
    }
    // The ring of the chosen theme, or of the keyboard.
    Rectangle {
        visible: root.active || root.focused || mouse.containsMouse
        x: -3
        y: face.y - 3
        width: face.width + 6
        height: face.height + 6
        radius: face.radius + 3
        color: "transparent"
        border.width: 3
        border.color: root.active ? Theme.accent : root.focused ? Theme.text : Theme.panelControl
    }
    // A line around it, for a theme as light or as dark as the page.
    Rectangle {
        visible: !root.active
        x: -1
        y: face.y - 1
        width: face.width + 2
        height: face.height + 2
        radius: face.radius + 1
        color: Theme.panelLine
    }
    Rectangle {
        id: face
        y: 2
        width: root.previewWidth
        height: 112
        radius: Theme.curve(10)
        color: root.preview.bg
        // The dynamic mock-up sits on the wallpaper it takes its colours from.
        Loader {
            anchors.fill: parent
            active: root.dynamicCard && Theming.wallpaperThumb !== ""
            sourceComponent: ClippingRectangle {
                radius: face.radius
                color: "transparent"
                Image {
                    anchors.fill: parent
                    source: FileUrl.of(Theming.wallpaperThumb)
                    sourceSize: Qt.size(480, 300)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    opacity: root.unavailable ? 0.35 : 1
                }
            }
        }
        Rectangle {
            visible: !root.unavailable
            x: 12
            y: 14
            width: 92
            height: 58
            radius: Theme.curve(7)
            color: root.preview.raised
            Text {
                x: 9
                y: 7
                text: "Aa"
                color: root.preview.fg
                font.family: Theme.font
                font.pixelSize: 14
                font.weight: Font.Bold
            }
        }
        Rectangle {
            visible: !root.unavailable
            anchors {
                right: parent.right
                rightMargin: 12
            }
            y: 52
            width: ok.implicitWidth + 26
            height: 20
            radius: Theme.curve(10)
            color: root.preview.accent
            Text {
                id: ok
                anchors.centerIn: parent
                text: I18n.tr("theming.previewButton")
                color: root.preview.accentFg
                font.family: Theme.font
                font.pixelSize: 11
                font.weight: Font.Bold
            }
        }
        Row {
            visible: !root.unavailable
            x: 12
            y: 90
            spacing: 6
            Repeater {
                model: root.preview.ansi.slice(1, 6)
                Rectangle {
                    required property string modelData
                    width: 11
                    height: 11
                    radius: Theme.curve(5.5)
                    color: modelData
                }
            }
        }
        Text {
            anchors {
                fill: parent
                margins: 12
            }
            visible: root.unavailable
            text: I18n.tr("theming.dynamicInstall", [Theming.dynamic.install ?? ""])
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.textSize(12)
        }
        CompactIconButton {
            anchors {
                right: parent.right
                top: parent.top
                margins: 6
            }
            visible: root.modelData.imported === true
            iconName: "trash"
            iconSize: 16
            normalColor: root.preview.fg
            enabled: !Theming.busy
            tooltip: I18n.tr("theming.removeImported")
            onClicked: Theming.removeTheme(root.modelData.id)
        }
    }
    Text {
        id: name
        y: 124
        width: root.previewWidth
        horizontalAlignment: Text.AlignHCenter
        text: root.dynamicCard ? I18n.tr("theming.dynamic") : root.modelData.name
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: Theme.text
        font.family: Theme.font
        font.pixelSize: Theme.textSize(13)
        font.weight: root.active ? 650 : 500
    }
    Loader {
        active: root.dynamicCard && !root.unavailable && mouse.containsMouse
        sourceComponent: HintTooltip {
            target: face
            text: I18n.tr("theming.dynamicHint")
            hovered: mouse.containsMouse
        }
    }
}
