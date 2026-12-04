import QtQuick
import QtMultimedia
import "../.."

// The picture of the Radio panel: the video-only stream of what mpv plays (Radio.videoStream, from radio.py video),
// muted, since mpv keeps the sound. follow() keeps it in step with mpv: its pause, and its position when they drift
// apart. The only file of the shell that needs QtMultimedia: RadioPanel loads it, and says so when the module is
// missing (the radio profile installs it).
// A seek in the stream takes seconds to play again, and until then position stays where it was sent: follow()
// waits for it instead of seeking again (which never let a frame through), seeks ahead by the time the last one
// took, and closes the small gaps that remain by playing a little faster or slower, which a silent picture hides.
Item {
    id: root
    property string source: ""
    property real start: 0
    readonly property bool loading: player.mediaStatus === MediaPlayer.LoadingMedia || player.mediaStatus === MediaPlayer.BufferingMedia || player.mediaStatus === MediaPlayer.StalledMedia
    property bool started: false
    // How far apart the picture and the sound may get before the picture jumps (paused: before it moves at all),
    // within what it plays at its own speed, and what status lags behind mpv.
    readonly property real jump: 3
    readonly property real tolerance: 0.6
    readonly property real near: 0.15
    readonly property real lag: 0.15
    // The seek still under way (ms, -1 for none), when it was sent, and how long the last one took to play (s).
    property real seekTarget: -1
    property real seekSent: 0
    property real seekTime: 2
    signal failed(string message)
    // Playing, follow() waits for it to play again; paused, the frame is all there is to wait for.
    function seek(seconds, playing) {
        player.playbackRate = 1;
        player.setPosition(seconds * 1000);
        seekTarget = playing ? player.position : -1;
        seekSent = Date.now();
    }
    function follow(seconds, paused) {
        if (!started)
            return;
        if (paused && player.playbackState === MediaPlayer.PlayingState)
            player.pause();
        else if (!paused && player.playbackState !== MediaPlayer.PlayingState)
            player.play();
        if (seekTarget >= 0) {
            // Still where it was sent: the stream is loading (8 s at most, then it may try again).
            if (Math.abs(player.position - seekTarget) < 1000 && Date.now() - seekSent < 8000)
                return;
            seekTime = Math.min(6, (Date.now() - seekSent) / 1000);
            seekTarget = -1;
        }
        const target = seconds + (paused ? 0 : lag);
        const drift = player.position / 1000 - target;
        if (player.seekable && (Math.abs(drift) > jump || paused && Math.abs(drift) > tolerance)) {
            seek(target + (paused ? 0 : seekTime), !paused);
            return;
        }
        player.playbackRate = paused || Math.abs(drift) < near ? 1 : Math.max(0.75, Math.min(1.5, 1 - drift / 2));
    }
    Rectangle {
        anchors.fill: parent
        radius: Theme.corner(12)
        color: "black"
    }
    MediaPlayer {
        id: player
        source: root.source
        videoOutput: output
        onMediaStatusChanged: {
            // Where mpv was, once the stream is known; from then on follow() keeps it there.
            if (!root.started && (mediaStatus === MediaPlayer.LoadedMedia || mediaStatus === MediaPlayer.BufferedMedia)) {
                root.started = true;
                if (root.start > 1 && seekable)
                    root.seek(root.start, true);
                play();
            }
        }
        onErrorOccurred: (error, message) => root.failed(message)
    }
    VideoOutput {
        id: output
        anchors.fill: parent
        anchors.margins: 1
        fillMode: VideoOutput.PreserveAspectFit
    }
}
