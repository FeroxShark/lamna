import QtQuick
import QtMultimedia
import qs.motion

// The wallpaper video of a locked monitor (Ferox 2026-11-15: in ghost the video
// keeps playing). mpvpaper is paused with the session locked
// (wallpaper/WallpaperVideo) and the lock surface covers it, so the view plays
// the same file, muted and looping, over the poster. It enters with a fade when
// the first frame arrives (the decoder takes ~1 s to start) and pauses with
// `playing` false (awake, the blur goes over a still frame). LockView loads it
// with an asynchronous Loader, only if the wallpaper is a video: QtMultimedia
// is not touched with an image wallpaper.
Item {
    id: root

    property string path
    property bool playing: true
    // The first frame arrived.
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
