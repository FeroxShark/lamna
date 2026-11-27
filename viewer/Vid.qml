import QtQuick
import QtMultimedia
import qs.theme

// A video with QtMultimedia (ffmpeg). It starts only when it is the one shown
// (`active`) and pauses as soon as it stops being it.
Item {
    id: root

    property url source
    property bool active: false

    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
    readonly property int position: player.position
    readonly property int duration: player.duration
    readonly property bool failed: player.error !== MediaPlayer.NoError
    // Ready once the first frame has arrived (so the fade never shows black).
    property bool hasFrame: false
    readonly property bool ready: hasFrame || failed

    function togglePlay() {
        if (playing)
            player.pause();
        else
            player.play();
    }
    function seekTo(ms: real) {
        player.position = Math.max(0, Math.min(duration > 0 ? duration : ms, Math.round(ms)));
    }
    function seekBy(ms: real) {
        seekTo(player.position + ms);
    }

    // Cuts the decoder and the audio right away (when the window closes).
    function shutdown() {
        player.stop();
        player.source = "";
    }

    onActiveChanged: {
        if (!active)
            player.pause();
        else if (player.mediaStatus >= MediaPlayer.LoadedMedia && player.playbackState !== MediaPlayer.PlayingState && player.position < player.duration)
            player.play();
    }

    MediaPlayer {
        id: player

        source: root.source
        videoOutput: out
        audioOutput: audio
        onMediaStatusChanged: {
            if (mediaStatus === MediaPlayer.LoadedMedia && root.active)
                play();
        }
        onErrorOccurred: (error, errorString) => console.warn("visor: video:", errorString) // i18n: no
    }
    MediaDevices {
        id: dispositivos
    }
    AudioOutput {
        id: audio

        // Without this Qt sticks to the output that was the default at open time, and
        // recreating the stream (resume after a pause) would go back to that one.
        device: dispositivos.defaultAudioOutput
        volume: Viewer.muted ? 0 : Viewer.volume * Viewer.volume * Viewer.volume
    }
    VideoOutput {
        id: out

        anchors.fill: parent
        fillMode: VideoOutput.PreserveAspectFit
    }
    Connections {
        enabled: !root.hasFrame
        target: out.videoSink

        function onVideoFrameChanged() {
            root.hasFrame = true;
        }
    }
}
