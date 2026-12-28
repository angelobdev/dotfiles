import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import ".."
import "Panel.js" as Panel

Button {
    id: root
    property bool destructive: false
    readonly property bool solid: Panel.solid(root)
    // Bar controls should not retain a focus highlight after mouse clicks.
    property bool keyboardFocusOnly: false
    // Text buttons keep their inset; small icon controls can opt out.
    property bool compact: false
    property string iconName: ""
    property url iconSource: ""
    property int iconSize: 20
    // Between the icon and the text.
    property int iconGap: 10
    property real corner: Theme.corner(11)
    property bool alignLeft: false
    property bool iconAfterText: false
    property int textElide: Text.ElideRight
    property string tooltip: ""
    // Lists with a moving selection (ListView.highlight) draw the highlighted background themselves.
    property bool highlightBackground: true
    // A text button that stands by itself (not a list row, a tab or a bar control) keeps a thin outline at rest,
    // so it reads as a button next to plain text, enabled or not.
    property bool outlined: false
    // Text and icon colour when neither destructive nor highlighted; the bar follows BarStyle.
    property color normalColor: Theme.text
    readonly property bool hasIcon: iconName !== "" || iconSource.toString() !== ""
    // What highlighted stands for, so the three read differently: "primary" is the one action a view is about
    // (accent fill), "state" is what is on or chosen (accent tint and text), "cursor" is where the keyboard
    // selection is in a list (neutral fill).
    property string tone: "primary"
    // A destructive one is not filled with the accent, on which the danger colour does not read: it takes a frame of its own.
    readonly property bool filled: highlighted && tone === "primary" && !destructive
    readonly property bool framed: highlighted && tone === "primary" && destructive
    readonly property color foreground: destructive ? Theme.dangerText : filled ? Theme.accentText : highlighted && tone === "state" ? Theme.accentLabel : normalColor
    readonly property color highlightColor: framed ? Theme.raised : tone === "primary" ? Theme.accent : tone === "state" ? Theme.active : Theme.selection
    // The keyboard is here. A ring says so: the fills of hover and highlights are too close to what is under them. Not
    // after a click; a list that keeps the focus itself sets this for its current row.
    property bool focusRing: keyboardFocusOnly ? visualFocus : activeFocus && focusReason !== Qt.MouseFocusReason
    implicitHeight: Theme.hit(36)
    implicitWidth: Math.max(Theme.hit(36), label.implicitWidth + (hasIcon ? iconSize + (text ? iconGap : 0) : 0) + leftPadding + rightPadding)
    leftPadding: compact ? 0 : 12
    rightPadding: compact ? 0 : 12
    font.family: Theme.font
    font.pixelSize: Theme.textSize(13)
    opacity: enabled ? 1 : 0.45
    // A press sinks by a couple of pixels whatever the width, so wide rows barely move and icons visibly do.
    scale: down ? 1 - Math.min(0.04, 6 / Math.max(width, 1)) : 1
    Behavior on scale {
        NumberAnimation {
            duration: Theme.motionFast
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.easeOut
        }
    }
    Accessible.name: text || tooltip
    // Enter presses the button as Space does, once: the repeats of a held key are taken as well, or whatever holds the
    // button would act on them.
    function enter(event) {
        if (!event.isAutoRepeat)
            click();
    }
    Keys.onReturnPressed: event => enter(event)
    Keys.onEnterPressed: event => enter(event)
    // The tooltip window exists only while the pointer is on the button (it shows after its own delay): a list
    // or a calendar month of buttons, rebuilt as it changes, does not create a window per button up front.
    Loader {
        active: root.tooltip !== "" && root.hovered
        sourceComponent: HintTooltip {
            target: root
            text: root.tooltip
            hovered: root.hovered && !root.down
        }
    }
    // Inside the button, so a list or a card that clips does not cut it, with the corners of its background. On the
    // accent it steps in from the edge, where its colour is close to that of the panel.
    Rectangle {
        readonly property bool inset: root.filled && root.highlightBackground
        anchors {
            fill: parent
            margins: inset ? 3 : 0
        }
        z: 1
        visible: root.focusRing
        color: "transparent"
        radius: Math.max(0, (root.background?.radius ?? 0) - anchors.margins)
        border.width: 2
        border.color: inset ? Theme.accentText : root.normalColor
    }
    contentItem: RowLayout {
        layoutDirection: root.iconAfterText ? Qt.RightToLeft : Qt.LeftToRight
        // The centering fillers must not add spacing, or centred icon+text buttons overflow their implicit width.
        spacing: 0
        Item {
            Layout.fillWidth: true
            visible: !root.alignLeft
        }
        Item {
            visible: root.hasIcon
            Layout.preferredWidth: root.iconSize
            Layout.preferredHeight: root.iconSize
            Icon {
                anchors.fill: parent
                visible: root.iconName !== ""
                name: root.iconName
                color: root.foreground
            }
            Image {
                anchors.fill: parent
                visible: root.iconName === ""
                source: root.iconSource
                fillMode: Image.PreserveAspectFit
                sourceSize: Qt.size(root.iconSize * 2, root.iconSize * 2)
            }
        }
        Item {
            visible: root.text !== "" && root.hasIcon
            Layout.preferredWidth: root.iconGap
        }
        Text {
            id: label
            visible: root.text !== ""
            Layout.fillWidth: root.alignLeft
            text: root.text
            font: root.font
            color: root.foreground
            verticalAlignment: Text.AlignVCenter
            elide: root.textElide
            textFormat: Text.PlainText
        }
        Item {
            Layout.fillWidth: true
            visible: !root.alignLeft
        }
    }
    background: Rectangle {
        radius: root.corner
        border.width: root.framed || root.outlined && !root.highlighted ? 1 : 0
        border.color: root.framed ? Theme.danger : root.outlined && root.solid ? Theme.panelEdge : Theme.stroke
        color: root.highlighted ? (root.highlightBackground ? root.highlightColor : "transparent") : root.down || root.hovered || (root.keyboardFocusOnly ? root.visualFocus : root.activeFocus) ? (root.solid ? Theme.selection : Theme.raised) : "transparent"
        Behavior on color {
            ColorAnimation {
                duration: Theme.motionFast
            }
        }
    }
}
