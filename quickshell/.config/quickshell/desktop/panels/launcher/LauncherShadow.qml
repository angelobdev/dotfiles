import QtQuick
import QtQuick.Effects
import "../.."

// The shadow under the shapes of the launcher, cut out where they are, as they are translucent. The compositor
// blurs what is behind any pixel of the launcher from an alpha of 0.28 (the desktop-launcher layer rule and its
// glass, rules.lua and plugins.lua): the shadow stays under it together with the scrim, or its edge would show.
Item {
    id: root
    // Items of the parent of this one.
    required property var shapes
    readonly property real strength: Math.max(0, Math.min(0.25, 1 - 0.72 / (1 - Math.min(0.7, Theme.scrim.a)) - 0.005))
    // Liquid glass draws its own (components/GlassEdge.qml).
    visible: !Theme.reduceEffects && !Theme.liquid
    component Shapes: Repeater {
        model: root.shapes
        delegate: Item {
            id: shape
            required property var modelData
            property bool solid: false
            x: modelData?.x ?? 0
            y: modelData?.y ?? 0
            width: modelData?.width ?? 0
            height: modelData?.height ?? 0
            scale: modelData?.scale ?? 1
            opacity: modelData?.visible ? modelData.opacity : 0
            RectangularShadow {
                visible: !shape.solid
                anchors.fill: parent
                offset.y: 8
                blur: 30
                spread: 4
                radius: shape.modelData?.radius ?? 0
                color: "black"
            }
            Rectangle {
                visible: shape.solid
                anchors.fill: parent
                radius: shape.modelData?.radius ?? 0
            }
        }
    }
    Item {
        id: shadows
        anchors.fill: parent
        layer.enabled: true
        visible: false
        Shapes {}
    }
    Item {
        id: cutout
        anchors.fill: parent
        layer.enabled: true
        visible: false
        Shapes {
            onItemAdded: (index, item) => item.solid = true
        }
    }
    MultiEffect {
        anchors.fill: parent
        source: shadows
        maskEnabled: true
        maskInverted: true
        maskSource: cutout
        opacity: root.strength
    }
}
