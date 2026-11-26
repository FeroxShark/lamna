import QtQuick
import QtMultimedia
import qs.theme

// Un video con QtMultimedia (ffmpeg). Empieza solo cuando es el que se ve
// (`active`) y se pausa en cuanto deja de serlo.
Item {
    id: root

    property url source
    property bool active: false

    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
    readonly property int position: player.position
    readonly property int duration: player.duration
    readonly property bool failed: player.error !== MediaPlayer.NoError
    // Listo cuando ya llegó el primer cuadro (así el fade no muestra negro).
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

    // Corta el decodificador y el audio ya (al cerrar la ventana).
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

        // Sin esto Qt se queda con la salida que era la general al abrir, y al
        // recrear el stream (reanudar tras una pausa) volvería a esa.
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
