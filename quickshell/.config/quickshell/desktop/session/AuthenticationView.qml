import QtQuick
import ".."
import "../components"

// What the polkit prompt shows (Authentication.qml has the logic): a square with a fingerprint that turns into the
// password field and back, the other way in under it, and who asks at the bottom of the screen. Esc and a click
// outside cancel. It lies on the scrim, dark in every theme: text outside the box is white, not a theme colour.
Item {
    id: root
    // Nothing is drawn in the middle until it is known whether there is a fingerprint to ask for.
    property bool ready: false
    property bool askPassword: true
    property bool readerWaiting: false
    // A password is on its way: the field waits.
    property bool checking: false
    // A finger is on the reader; the field stays usable.
    property bool scanning: false
    property bool responseVisible: false
    property string message: ""
    property string placeholder: ""
    // What PAM itself says (a locked account): rare, so they have a line only when there are any.
    property string note: ""
    property bool noteIsError: false
    // [{ name, label }], shown only when there is a choice.
    property var identities: []
    property string identity: ""
    // What the on-screen keyboard covers at the bottom.
    property real bottomInset: 0
    property bool rejected: false
    // Accepted: the box turns green for the moment it stays.
    property bool granted: false
    // Fixed, not the success and warning of the theme: some themes have those in other hues (a yellow success, a blue
    // warning), and here the colour is all that tells the states apart. Mid tones, for light and dark boxes.
    readonly property color tone: granted ? "#4caf6a" : rejected ? Theme.danger : checking || scanning ? "#dba82f" : "transparent"
    readonly property bool toned: granted || rejected || checking || scanning
    // Changes move only once the first state is on screen: the prompt opens as it is.
    property bool settled: false
    property real shift: 0
    readonly property alias text: response.text
    signal submitted(string text)
    signal passwordAsked
    signal fingerprintAsked
    signal identityChosen(string name)
    signal cancelled
    function reset() {
        settled = false;
        rejected = false;
        response.clear();
        response.forceActiveFocus();
        settle.restart();
    }
    function clear() {
        response.clear();
    }
    function refuse() {
        rejected = true;
        if (Theme.motionNormal > 0)
            shake.restart();
    }
    // A wrong password: the box shakes and stays red until the next key.
    function reject() {
        response.clear();
        fingerRefused.stop();
        refuse();
    }
    // A finger that does not match: red for a moment, and what is typed stays.
    function refuseFinger() {
        refuse();
        fingerRefused.restart();
    }
    Timer {
        id: fingerRefused
        interval: 1200
        onTriggered: root.rejected = false
    }
    onReadyChanged: if (ready)
        settle.restart()
    Timer {
        id: settle
        interval: 50
        onTriggered: root.settled = root.ready
    }
    SequentialAnimation {
        id: shake
        NumberAnimation {
            target: root
            property: "shift"
            to: 10
            duration: 50
        }
        NumberAnimation {
            target: root
            property: "shift"
            to: -10
            duration: 80
        }
        NumberAnimation {
            target: root
            property: "shift"
            to: 6
            duration: 70
        }
        NumberAnimation {
            target: root
            property: "shift"
            to: 0
            duration: 60
        }
    }
    MouseArea {
        anchors.fill: parent
        onClicked: root.cancelled()
    }
    Rectangle {
        id: box
        anchors.centerIn: parent
        anchors.horizontalCenterOffset: root.shift
        width: root.askPassword ? Math.min(320, parent.width - 48) : Theme.hit(128)
        height: root.askPassword ? Theme.hit(48) : Theme.hit(128)
        radius: Math.min(Theme.radius, height / 2)
        opacity: root.ready ? 1 : 0
        color: root.toned ? Qt.tint(Theme.background, Qt.alpha(root.tone, 0.14)) : Theme.background
        border.width: root.toned ? Math.max(2, Theme.frameWidth) : Theme.frameWidth
        border.color: root.toned ? root.tone : Theme.frameActive
        GlassEdge {}
        Behavior on color {
            enabled: root.settled
            ColorAnimation {
                duration: Theme.motionFast
            }
        }
        Behavior on border.color {
            enabled: root.settled
            ColorAnimation {
                duration: Theme.motionFast
            }
        }
        Behavior on width {
            enabled: root.settled
            NumberAnimation {
                duration: Theme.motionSlow
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOut
            }
        }
        Behavior on height {
            enabled: root.settled
            NumberAnimation {
                duration: Theme.motionSlow
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.easeOut
            }
        }
        Behavior on opacity {
            NumberAnimation {
                duration: Theme.motionFast
            }
        }
        Icon {
            anchors.centerIn: parent
            width: Math.min(Theme.hit(72), box.height * 0.6)
            height: width
            name: "fingerprint"
            color: root.granted ? root.tone : Theme.text
            opacity: root.askPassword ? 0 : 1
            visible: opacity > 0
            Accessible.role: Accessible.StaticText
            Accessible.name: I18n.tr("authentication.touchReader")
            Behavior on opacity {
                enabled: root.settled
                NumberAnimation {
                    duration: Theme.motionNormal
                }
            }
        }
        // It has the focus under the fingerprint too: typing the password goes to it at once.
        InputField {
            id: response
            anchors.fill: parent
            leftPadding: 16
            rightPadding: 16
            background: null
            opacity: !root.askPassword ? 0 : root.checking || root.granted ? 0.5 : 1
            readOnly: root.checking || root.granted
            echoMode: root.responseVisible ? TextInput.Normal : TextInput.Password
            placeholderText: root.placeholder
            Accessible.name: root.placeholder
            Accessible.description: root.rejected ? I18n.tr("authentication.failed") : ""
            onTextEdited: {
                root.rejected = false;
                if (!root.askPassword)
                    root.passwordAsked();
            }
            onAccepted: if (root.askPassword && !readOnly) {
                root.rejected = false;
                root.submitted(text);
            }
            Behavior on opacity {
                enabled: root.settled
                NumberAnimation {
                    duration: Theme.motionNormal
                }
            }
        }
        // The square itself is not a way out, nor a text field for the pointer.
        MouseArea {
            anchors.fill: parent
            visible: !root.askPassword
        }
    }
    Column {
        anchors {
            top: box.bottom
            topMargin: 12
            horizontalCenter: parent.horizontalCenter
        }
        width: Math.min(Theme.dialogNarrow, parent.width - 48)
        spacing: 10
        ActionButton {
            id: other
            // Its place stays while a password is checked, so nothing below moves.
            readonly property bool offered: root.ready && !root.granted && (!root.askPassword || root.readerWaiting)
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.askPassword ? I18n.tr("authentication.useFingerprint") : I18n.tr("authentication.usePassword")
            normalColor: "#ccffffff"
            opacity: offered ? 1 : 0
            enabled: offered
            background: Rectangle {
                radius: Theme.corner(11)
                color: other.down || other.hovered || other.visualFocus ? "#22ffffff" : "transparent"
            }
            onClicked: {
                root.askPassword ? root.fingerprintAsked() : root.passwordAsked();
                response.forceActiveFocus();
            }
        }
        ChoiceChips {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(naturalWidth, parent.width)
            visible: root.identities.length > 1
            options: root.identities
            current: root.identity
            onChosen: name => {
                root.identityChosen(name);
                response.forceActiveFocus();
            }
        }
        Text {
            width: parent.width
            visible: text !== ""
            text: root.note
            color: root.noteIsError ? "#ffffff" : "#ccffffff"
            font.family: Theme.font
            font.pixelSize: Theme.textSize(12)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
        }
        // In words too, not only the colour and the shake; the last line, so nothing moves as it comes and goes.
        Text {
            width: parent.width
            visible: root.rejected
            text: I18n.tr("authentication.failed")
            color: "#ffffff"
            font.family: Theme.font
            font.pixelSize: Theme.textSize(13)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
        }
    }
    Text {
        anchors {
            bottom: parent.bottom
            bottomMargin: 40 + root.bottomInset
            horizontalCenter: parent.horizontalCenter
        }
        width: Math.min(Theme.dialogWide, parent.width - 48)
        text: root.message
        color: "#99ffffff"
        font.family: Theme.font
        font.pixelSize: Theme.textSize(13)
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        maximumLineCount: 3
        elide: Text.ElideRight
        textFormat: Text.PlainText
    }
}
