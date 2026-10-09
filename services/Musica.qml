pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// La música que suena, por MPRIS (Spotify, el navegador...). La usa la
// pantalla de bloqueo (bloqueo/BloqueoVista): título, artista, tapa y los
// tres botones. La vista no le habla al reproductor: pasa por acá.
//
//     Musica.player               el que suena, o el último que sonó, o null
//     Musica.alternar()           play / pausa
//     Musica.siguiente()  Musica.anterior()
Singleton {
    id: root

    // El que está sonando; si ninguno, el último que sonó mientras sigue
    // abierto; si tampoco, el primero que tenga un tema cargado. Sin tema
    // no hay nada que mostrar.
    readonly property MprisPlayer player: {
        const all = Mpris.players.values;
        const playing = all.find(p => p.isPlaying);
        if (playing)
            return playing;
        if (_last && all.includes(_last) && _last.trackTitle !== "")
            return _last;
        return all.find(p => p.trackTitle !== "") ?? null;
    }
    readonly property bool hasTrack: player !== null && player.trackTitle !== ""

    property MprisPlayer _last: null
    onPlayerChanged: {
        if (player?.isPlaying)
            _last = player;
    }

    function alternar() {
        if (player?.canTogglePlaying)
            player.togglePlaying();
    }
    function siguiente() {
        if (player?.canGoNext)
            player.next();
    }
    function anterior() {
        if (player?.canGoPrevious)
            player.previous();
    }
}
