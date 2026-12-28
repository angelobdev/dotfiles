import QtQuick
import QtQuick.Shapes
import ".."
import "CaptureModel.js" as CaptureModel

// One mark on a screenshot (capture/CaptureModel.js), in the coordinates of the monitor.
Item {
    id: root
    required property var mark
    // The frozen screen, which the pixels are made of.
    required property Item picture
    readonly property var box: CaptureModel.box(mark)
    readonly property real stroke: CaptureModel.STROKES[mark.size]
    anchors.fill: parent
    Loader {
        active: root.mark.kind === "rectangle"
        x: root.box.x
        y: root.box.y
        sourceComponent: Rectangle {
            width: root.box.width
            height: root.box.height
            radius: 4
            color: "transparent"
            border.width: root.stroke
            border.color: root.mark.color
        }
    }
    Loader {
        active: root.mark.kind === "ellipse"
        x: root.box.x
        y: root.box.y
        sourceComponent: Shape {
            width: root.box.width
            height: root.box.height
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: root.stroke
                strokeColor: root.mark.color
                fillColor: "transparent"
                PathAngleArc {
                    centerX: root.box.width / 2
                    centerY: root.box.height / 2
                    radiusX: Math.max(0, (root.box.width - root.stroke) / 2)
                    radiusY: Math.max(0, (root.box.height - root.stroke) / 2)
                    startAngle: 0
                    sweepAngle: 360
                }
            }
        }
    }
    Loader {
        active: root.mark.kind === "arrow"
        sourceComponent: Shape {
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: 1
                strokeColor: root.mark.color
                joinStyle: ShapePath.RoundJoin
                fillColor: root.mark.color
                PathSvg {
                    path: CaptureModel.arrowPath(root.mark)
                }
            }
        }
    }
    Loader {
        active: root.mark.kind === "pen" || root.mark.kind === "highlighter"
        sourceComponent: Shape {
            readonly property bool wide: root.mark.kind === "highlighter"
            // The whole line at once, so it does not darken where it crosses itself.
            opacity: wide ? 0.45 : 1
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: root.stroke * (wide ? 5 : 1)
                strokeColor: root.mark.color
                fillColor: "transparent"
                capStyle: wide ? ShapePath.FlatCap : ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg {
                    path: CaptureModel.penPath(root.mark.points)
                }
            }
        }
    }
    Loader {
        active: root.mark.kind === "text"
        x: root.mark.x1
        y: root.mark.y1
        sourceComponent: Text {
            text: root.mark.text
            textFormat: Text.PlainText
            color: root.mark.color
            font.family: Theme.font
            font.weight: Font.DemiBold
            font.pixelSize: CaptureModel.TEXTS[root.mark.size]
        }
    }
    // Large cells, each the mean of what is under it, which is not in the file.
    Loader {
        active: root.mark.kind === "pixelate" && root.box.width >= 1 && root.box.height >= 1
        x: root.box.x
        y: root.box.y
        sourceComponent: ShaderEffect {
            readonly property var source: ShaderEffectSource {
                sourceItem: root.picture
                sourceRect: Qt.rect(root.box.x, root.box.y, root.box.width, root.box.height)
            }
            readonly property real cell: [8, 14, 24][root.mark.size]
            readonly property size extent: Qt.size(width, height)
            width: root.box.width
            height: root.box.height
            fragmentShader: "../assets/shaders/pixelate.frag.qsb"
        }
    }
    Loader {
        active: root.mark.kind === "number"
        x: root.box.x
        y: root.box.y
        sourceComponent: Rectangle {
            width: root.box.width
            height: width
            radius: width / 2
            color: root.mark.color
            border.width: 2
            border.color: CaptureModel.inkOn(color)
            Text {
                anchors.centerIn: parent
                text: root.mark.number
                color: CaptureModel.inkOn(parent.color)
                font.family: Theme.font
                font.weight: Font.Bold
                font.pixelSize: parent.width * 0.52
            }
        }
    }
}
