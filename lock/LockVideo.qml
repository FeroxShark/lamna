import QtQuick
import QtMultimedia
import qs.motion

// El video de fondo de un monitor bloqueado (Ferox 2026-11-15: en fantasma
// el video sigue andando). mpvpaper se pausa con la sesión bloqueada
// (fondo/FondoVideo) y la superficie del lock lo tapa, así que la vista
// reproduce el mismo archivo, mudo y en loop, encima del póster. Entra con un
// fade cuando llega el primer cuadro (el decodificador tarda ~1 s en
// arrancar) y se pausa con `playing` en falso (despierta, el desenfoque va
// sobre un cuadro quieto). La carga BloqueoVista con un Loader asíncrono, solo
// si el fondo es un video: QtMultimedia no se toca con un fondo de imagen.
Item {
    id: root

    property string path
    property bool playing: true
    // Llegó el primer cuadro.
    readonly property bool ready: video.position > 0

    Video {
        id: video

        anchors.fill: parent
        source: root.path === "" ? "" : "file://" + root.path
        fillMode: VideoOutput.PreserveAspectCrop
        loops: MediaPlayer.Infinite
        muted: true
        opacity: fadeIn.value
        Component.onCompleted: if (root.playing) play()
    }
    onPlayingChanged: playing ? video.play() : video.pause()

    Spring {
        id: fadeIn
        token: Motion.smooth
        fade: true
        to: root.ready ? 1 : 0
    }
}
