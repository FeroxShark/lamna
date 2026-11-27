pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris

// The music playing, over MPRIS (Spotify, the browser...). Used by the lock
// screen (lock/LockView): title, artist, cover and the three buttons. The
// view does not talk to the player: it goes through here.
//
//     Music.player               the one playing, or the last that played, or null
//     Music.toggle()             play / pause
//     Music.next()  Music.previous()
Singleton {
    id: root

    // The one playing; if none, the last that played while it stays open; failing
    // that too, the first with a track loaded. Without a track there is nothing
    // to show.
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

    function toggle() {
        if (player?.canTogglePlaying)
            player.togglePlaying();
    }
    function next() {
        if (player?.canGoNext)
            player.next();
    }
    function previous() {
        if (player?.canGoPrevious)
            player.previous();
    }
}
