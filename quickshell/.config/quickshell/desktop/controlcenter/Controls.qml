import QtQuick
import QtQuick.Layouts
import ".."
import "../components"
import "../services"

// The Control Center: separate pieces under the right end of the bar, the same with every theme. What a piece has more of
// unrolls in a piece under it. Config.controlCenterModules says which pieces there are, not where.
Overlay {
    id: root
    panelName: "controls"
    pullHeight: view.y + view.height
    solid: false
    readonly property var modules: Config.controlCenterModules
    function has(name) {
        return modules.includes(name);
    }
    // Rotation lock does nothing in laptop mode, so its piece appears only in tablet mode.
    readonly property bool showRotation: (has("switches") || has("rotation")) && Tablet.available && Tablet.active
    property bool focusDetails: ShellState.recall("controls/focusDetails", false)
    onFocusDetailsChanged: ShellState.remember("controls/focusDetails", focusDetails)
    property bool idleDetails: ShellState.recall("controls/idleDetails", false)
    onIdleDetailsChanged: ShellState.remember("controls/idleDetails", idleDetails)
    property bool nightDetails: ShellState.recall("controls/switchDetails", false)
    onNightDetailsChanged: ShellState.remember("controls/switchDetails", nightDetails)
    property bool mediaDetails: ShellState.recall("controls/mediaExpanded", false)
    onMediaDetailsChanged: ShellState.remember("controls/mediaExpanded", mediaDetails)
    property bool brightnessDetails: ShellState.recall("controls/brightnessExpanded", Config.expandMonitors)
    onBrightnessDetailsChanged: ShellState.remember("controls/brightnessExpanded", brightnessDetails)
    property bool audioDetails: ShellState.recall("controls/audioExpanded", Config.expandAudioDevices)
    onAudioDetailsChanged: ShellState.remember("controls/audioExpanded", audioDetails)
    // The details of the switches, one at a time.
    function unroll(name) {
        focusDetails = name === "focus" && !focusDetails;
        idleDetails = name === "idle" && !idleDetails;
        nightDetails = name === "night" && !nightDetails;
    }
    function nightStatus() {
        if (!NightShift.available)
            return I18n.tr("nightShift.missing");
        if (NightShift.mode === "on")
            return I18n.tr("nightShift.kelvin", [NightShift.temperature]);
        if (NightShift.mode === "auto")
            return NightShift.active ? I18n.tr("nightShift.until", [Config.nightShiftEnd]) : I18n.tr("nightShift.from", [Config.nightShiftStart]);
        return I18n.tr("common.off");
    }
    // Scrolls on a low screen, with everything unrolled. The room around the pieces is for their shadows.
    Flickable {
        id: view
        readonly property int room: 34
        // Narrower than the other side panels (Config.controlCenterWidth, 400 by default): the pieces have no margins
        // around them.
        readonly property real span: Math.min(Theme.hit(Math.max(348, Math.round(Config.controlCenterWidth * 0.87))), parent.width - 24)
        anchors {
            top: parent.top
            right: parent.right
            topMargin: Theme.barReserved
        }
        width: span + 12 + room
        height: Math.min(contentHeight, parent.height - Theme.barReserved)
        contentHeight: grid.implicitHeight + 16 + room
        interactive: contentHeight > height
        clip: interactive
        boundsBehavior: Flickable.StopAtBounds
        // A click between the pieces is one beside the panel.
        MouseArea {
            width: view.width
            height: view.contentHeight
            onClicked: ShellState.close()
        }
        GridLayout {
            id: grid
            // Half of the width, less the gap: a pill, or two circles.
            readonly property real half: (width - columnSpacing) / 2
            x: view.room
            y: 16
            width: view.span
            columns: 2
            rowSpacing: 12
            columnSpacing: 12
            NetworkPiece {
                visible: root.has("network")
                Layout.preferredWidth: grid.half
                Layout.fillWidth: true
            }
            MediaPiece {
                visible: root.has("media")
                Layout.preferredWidth: grid.half
                Layout.fillWidth: true
                // Beside two pills.
                Layout.rowSpan: 2
                onDetailsRequested: root.mediaDetails = !root.mediaDetails
            }
            BluetoothPiece {
                visible: root.has("bluetooth")
                Layout.preferredWidth: grid.half
                Layout.fillWidth: true
            }
            MediaDetails {
                Layout.columnSpan: 2
                Layout.fillWidth: true
                expanded: root.mediaDetails && root.has("media")
            }
            PillPiece {
                visible: root.has("switches") || root.has("doNotDisturb")
                Layout.preferredWidth: grid.half
                Layout.fillWidth: true
                checkable: true
                icon: Notices.quiet ? "bell-off" : "bell"
                title: I18n.tr("notifications.doNotDisturb")
                status: Focus.active ? I18n.tr("focus.minutesLeft", [Focus.minutesLeft]) : Notices.quiet ? I18n.tr("common.on") : I18n.tr("common.off")
                checked: Notices.quiet
                tooltip: Notices.quiet ? I18n.tr("notifications.silenced") : I18n.tr("notifications.enabled")
                hasDetails: true
                onTriggered: Notices.setQuiet(!Notices.quiet)
                onDetailsRequested: root.unroll("focus")
            }
            RowLayout {
                visible: root.has("switches") || root.has("idle")
                Layout.preferredWidth: grid.half
                Layout.fillWidth: true
                spacing: grid.columnSpacing
                CirclePiece {
                    Layout.fillWidth: true
                    icon: "coffee"
                    title: I18n.tr("idle.keepAwake")
                    status: Idle.timed ? Idle.timeLeft : Idle.keepAwake ? I18n.tr("idle.inhibited") : I18n.tr("idle.automatic")
                    checked: Idle.keepAwake
                    hasDetails: true
                    onDetailsRequested: root.unroll("idle")
                    onTriggered: Idle.setKeepAwake(!Idle.keepAwake)
                }
                CirclePiece {
                    visible: root.has("switches")
                    Layout.fillWidth: true
                    icon: "night"
                    title: I18n.tr("nightShift.title")
                    status: root.nightStatus()
                    checked: NightShift.active
                    available: NightShift.available
                    hasDetails: NightShift.available
                    onTriggered: NightShift.toggle()
                    onDetailsRequested: root.unroll("night")
                }
            }
            FocusDetails {
                Layout.columnSpan: 2
                Layout.fillWidth: true
                expanded: root.focusDetails && (root.has("switches") || root.has("doNotDisturb"))
            }
            IdleDetails {
                Layout.columnSpan: 2
                Layout.fillWidth: true
                expanded: root.idleDetails && (root.has("switches") || root.has("idle"))
            }
            NightShiftDetails {
                Layout.columnSpan: 2
                Layout.fillWidth: true
                expanded: root.nightDetails && NightShift.available && root.has("switches")
            }
            PillPiece {
                visible: root.showRotation
                Layout.columnSpan: 2
                Layout.fillWidth: true
                checkable: true
                icon: Tablet.locked ? "rotate-lock" : "rotate"
                title: I18n.tr("tablet.rotationLock")
                status: Tablet.locked ? I18n.tr("tablet.locked") : I18n.tr("tablet.rotatesAutomatically")
                checked: Tablet.locked
                onTriggered: Tablet.setLocked(!Tablet.locked)
            }
            SliderPiece {
                id: brightness
                visible: root.has("brightness")
                Layout.columnSpan: 2
                Layout.fillWidth: true
                icon: "sun"
                title: I18n.tr("brightness.title")
                value: Brightness.primary?.available ? Brightness.displayPercent(Brightness.primary) + "%" : "—"
                // With one screen there is nothing more to show.
                hasDetails: Brightness.others.length > 0
                detailsTooltip: I18n.tr("brightness.otherDisplays")
                onDetailsRequested: root.brightnessDetails = !root.brightnessDetails
                slider.from: 1
                slider.to: 100
                slider.stepSize: 1
                slider.enabled: Brightness.primary?.available ?? false
                slider.Accessible.name: I18n.tr("brightness.primaryDisplay")
                Connections {
                    target: brightness.slider
                    function onMoved() {
                        Brightness.setBrightness(Brightness.primary, brightness.slider.value);
                    }
                }
                Binding {
                    target: brightness.slider
                    property: "value"
                    when: !brightness.slider.pressed
                    value: Brightness.displayPercent(Brightness.primary)
                }
            }
            BrightnessDetails {
                Layout.columnSpan: 2
                Layout.fillWidth: true
                // Also by itself when a screen does not answer.
                expanded: root.has("brightness") && (root.brightnessDetails && Brightness.others.length > 0 || Brightness.error !== "")
            }
            SliderPiece {
                id: sound
                visible: root.has("audio")
                Layout.columnSpan: 2
                Layout.fillWidth: true
                icon: Audio.muted ? "volume-muted" : "volume-high"
                iconTooltip: Audio.muted ? I18n.tr("audio.unmute") : I18n.tr("audio.mute")
                title: I18n.tr("audio.sound")
                value: Audio.volume + "%"
                hasDetails: true
                detailsTooltip: I18n.tr("audio.devices")
                onIconClicked: Audio.toggleMute()
                onDetailsRequested: root.audioDetails = !root.audioDetails
                slider.enabled: !!Audio.sink
                slider.Accessible.name: I18n.tr("audio.outputVolume")
                Connections {
                    target: sound.slider
                    function onMoved() {
                        Audio.setVolume(sound.slider.value);
                    }
                }
                Binding {
                    target: sound.slider
                    property: "value"
                    when: !sound.slider.pressed
                    value: Audio.volume / 100
                }
            }
            AudioDetails {
                Layout.columnSpan: 2
                Layout.fillWidth: true
                expanded: root.audioDetails && root.has("audio")
            }
            Piece {
                Layout.columnSpan: 2
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: Math.max(Theme.hit(124), settingsLabel.implicitWidth + 40)
                implicitHeight: Theme.hit(44)
                title: I18n.tr("settings.title")
                tooltip: I18n.tr("settings.open")
                onTriggered: ShellState.openSection("settings", ShellState.recall("settings/section", "appearance"), ShellState.activeScreen, false)
                Text {
                    id: settingsLabel
                    anchors.centerIn: parent
                    text: parent.title
                    color: Theme.text
                    font.family: Theme.font
                    font.pixelSize: Theme.textSize(13)
                    font.weight: 650
                }
            }
        }
    }
}
