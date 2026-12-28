import QtQuick
import QtQuick.Controls
import QtQuick.Window
import Quickshell.Widgets
import "../.."
import "../../components"
import "../../services"
import "../../components/FileUrl.js" as FileUrl

// Glass, on the theme page: how clear or dense it is, with a piece of it over the wallpaper. The other options are on a
// page of their own (GlassPage.qml).
Rectangle {
    id: root
    signal advanced
    readonly property var entry: (Theming.glass ?? []).find(item => item.option === "density") ?? null
    implicitHeight: Math.max(212, words.height + more.height + 54)
    radius: Theme.curve(16)
    color: Theme.panelCard
    Column {
        id: words
        x: 20
        y: 18
        width: Math.min(340, sample.x - 40)
        spacing: 6
        Text {
            text: I18n.tr("theming.glass")
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.textSize(14)
            font.weight: 600
        }
        Text {
            width: parent.width
            text: I18n.tr("theming.glassCardHint")
            wrapMode: Text.WordWrap
            color: Theme.panelMuted
            font.family: Theme.font
            font.pixelSize: Theme.textSize(13)
        }
    }
    ActionButton {
        id: more
        x: 20
        anchors {
            bottom: parent.bottom
            bottomMargin: 18
        }
        implicitHeight: Theme.hit(32)
        corner: Theme.curve(height / 2)
        leftPadding: 14
        rightPadding: 14
        outlined: true
        text: I18n.tr("theming.glassSettings")
        onClicked: root.advanced()
    }
    // A part of the wallpaper at the size it has on the screen.
    ClippingRectangle {
        id: sample
        anchors {
            top: parent.top
            topMargin: 16
            right: parent.right
            rightMargin: 18
        }
        width: Math.min(400, root.width / 2)
        height: 124
        radius: Theme.curve(14)
        color: Theme.panelControl
        Item {
            id: wall
            width: sample.width
            height: sample.height
            clip: true
            Image {
                x: -Math.round(width * 0.37037)
                y: -Math.round(height * 0.24444)
                width: Screen.width
                height: Screen.height
                source: Theming.wallpaper !== "" ? FileUrl.of(Theming.wallpaper) : ""
                sourceSize: Qt.size(width * Screen.devicePixelRatio, height * Screen.devicePixelRatio)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
            }
        }
        ShaderEffectSource {
            id: wallTexture
            sourceItem: wall
            sourceRect: Qt.rect(0, 0, wall.width, wall.height)
            textureSize: Qt.size(wall.width * Screen.devicePixelRatio, wall.height * Screen.devicePixelRatio)
            mipmap: true
            visible: false
        }
        GlassLens {
            under: wallTexture
            x: -200
            y: 32
            width: sample.width + 160
            height: 60
            density: slider.value
        }
        GlassLens {
            under: wallTexture
            x: sample.width - 28
            y: 32
            width: 60
            height: 60
            density: slider.value
        }
    }
    Item {
        anchors {
            top: sample.bottom
            topMargin: 12
            left: sample.left
            right: sample.right
        }
        height: 44
        component Side: Text {
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.text
            font.family: Theme.font
            font.pixelSize: Theme.textSize(13)
        }
        Side {
            id: clear
            text: I18n.tr("theming.glassClear")
        }
        Side {
            id: dense
            anchors.right: parent.right
            text: I18n.tr("theming.glassDense")
        }
        PieceSlider {
            id: slider
            // From the first move until the saved value comes back, it keeps its own (as GlassPage.qml).
            property bool holding: false
            anchors {
                left: clear.right
                leftMargin: 14
                right: dense.left
                rightMargin: 14
                verticalCenter: parent.verticalCenter
            }
            knobWidth: 28
            knobHeight: 20
            fill: Theme.accent
            groove: Theme.panelControl
            from: root.entry?.min ?? 0
            to: root.entry?.max ?? 1
            stepSize: root.entry?.step ?? 0.05
            snapMode: Slider.SnapAlways
            Accessible.name: I18n.tr("theming.glass")
            Binding on value {
                when: !slider.pressed && !slider.holding
                value: root.entry?.value ?? 0.5
            }
            function commit() {
                commitLater.stop();
                if (root.entry && Math.abs(value - root.entry.value) > stepSize / 2)
                    Theming.setGlass("density", value);
                else
                    holding = false;
            }
            // Each change reloads Hyprland: a drag commits on release, arrow keys after a pause.
            onMoved: {
                holding = true;
                if (!pressed)
                    commitLater.restart();
            }
            onPressedChanged: if (!pressed && holding)
                commit()
            Connections {
                target: root
                function onEntryChanged() {
                    if (!slider.pressed && !commitLater.running)
                        slider.holding = false;
                }
            }
            Timer {
                id: commitLater
                interval: 450
                onTriggered: slider.commit()
            }
        }
    }
}
