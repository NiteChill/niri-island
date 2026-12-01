pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

import ".."

// What's playing (MPRIS): the player shown, its track and timeline (an anchor the shell extrapolates from:
// players only report seeks and changes), its controls, the cover's color, the real sound levels for the
// bars (cava, only while bars are on screen), and whether the player is the window in front.
Singleton {
    id: root

    // MEDIA (MPRIS: what's playing, in any app that publishes it)
    // ==========================================

    // media: {
    //   active: bool       a player has a track (playing or paused)
    //   playing: bool
    //   title, artist, album, app: string     app = the player's name ("Spotify", "Firefox")
    //   artUrl: string     cover art (file:// or https://), "" if none
    //   length: real       seconds (0 = unknown, e.g. a live stream). If the player stops giving it
    //                      mid-track, the one it gave before (Sys then counts the position; canSeek false)
    //   canPlayPause, canNext, canPrevious, canSeek: bool
    // }
    // The player shown: the one playing, else the last one that played, else any with a track.
    readonly property var media: {
        const p = _mediaPlayer;
        if (!p)
            return {
                "active": false,
                "playing": false,
                "title": "",
                "artist": "",
                "album": "",
                "app": "",
                "artUrl": "",
                "length": 0,
                "canPlayPause": false,
                "canNext": false,
                "canPrevious": false,
                "canSeek": false
            };
        return {
            "active": (p.trackTitle || "") !== "",
            "playing": p.isPlaying,
            "title": p.trackTitle || "",
            "artist": p.trackArtist || "",
            "album": p.trackAlbum || "",
            "app": p.identity || "",
            "artUrl": p.trackArtUrl || "",
            "length": _mediaLengthGuessed ? _knownLength : _reportedLength,
            "canPlayPause": p.canTogglePlaying,
            "canNext": p.canGoNext,
            "canPrevious": p.canGoPrevious,
            "canSeek": p.canSeek && p.positionSupported && !_mediaLengthGuessed
        };
    }
    // The length the player gave for this track, kept in case it stops giving it. Zen/Firefox guess the
    // length and position from the page's <video>/<audio> when the site doesn't report them (YouTube Music
    // doesn't), and give up while the tab has more than one (Firefox's MediaPlaybackStatus: "Count != 1"),
    // e.g. YouTube Music's short clip on the song's page: no length, position 0, no signals. A track that
    // started with a length keeps it (same player, title and artist) and Sys counts the time on from the
    // last real position, pausing with the player. A track that never gave one has no timeline.
    readonly property real _reportedLength: _freshLength()
    readonly property string _trackKey: _freshKey()
    property real _knownLength: 0
    property string _knownLengthKey: ""
    readonly property bool _mediaLengthGuessed: _reportedLength <= 0 && _knownLength > 0 && _knownLengthKey === _trackKey && _trackKey !== ""
    // read straight from the player: Quickshell updates a new track's title, artist and length one by one,
    // in no set order, so the bindings above can lag behind for a moment (see CLAUDE.md, QML gotchas)
    function _freshLength() {
        const p = _mediaPlayer;
        return p && p.lengthSupported && p.length > 0 ? p.length : 0;
    }
    function _freshKey() {
        const p = _mediaPlayer;
        return p ? [p.dbusName, p.trackTitle || "", p.trackArtist || ""].join("\n") : "";
    }
    function _lengthLost() {
        return _freshLength() <= 0 && _knownLength > 0 && _knownLengthKey === _freshKey();
    }
    // once the player's change has fully landed (callLater): a new track learns its own length (or none,
    // so the last song's can't carry over), a length that comes back makes the position real again
    function _relearnLength() {
        const len = _freshLength(), key = _freshKey();
        if (len > 0 || key !== _knownLengthKey) {
            _knownLength = len;
            _knownLengthKey = key;
        }
        if (len > 0)
            _readMediaPosition();
    }
    on_ReportedLengthChanged: Qt.callLater(_relearnLength)
    on_TrackKeyChanged: Qt.callLater(_relearnLength)
    // where the track is. Players only say it now and then (a seek, play / pause, a new track: Quickshell's
    // positionChanged), so Sys keeps an anchor (position + when + how fast) and works the rest out itself;
    // nothing polls. mediaTimelineChanged fires when the anchor moves (a jump or a speed change): whoever
    // shows the position reads mediaPositionNow() then and animates from there at mediaRate.
    // Quickshell's own estimate isn't used between reports: it jumps when the rate changes, and Zen/Firefox
    // set the rate to 0 for a moment after a seek (buffering) while still "Playing", which froze the bar.
    signal mediaTimelineChanged
    readonly property real mediaRate: _anchorRate
    function mediaPositionNow() {
        const pos = _anchorPos + (Date.now() - _anchorAt) / 1000 * _anchorRate;
        return Math.max(0, media.length > 0 ? Math.min(media.length, pos) : pos);
    }
    property real _anchorPos: 0
    property real _anchorAt: 0
    property real _anchorRate: 0
    // playing = moves at the player's rate (a rate of 0 while "Playing" is a buffering blip: taken as 1)
    readonly property real _mediaSpeed: {
        const p = _mediaPlayer;
        if (!p || !media.playing)
            return 0;
        return p.rate > 0 ? p.rate : 1;
    }
    function _anchorTo(pos) {
        _anchorPos = pos;
        _anchorAt = Date.now();
        _anchorRate = _mediaSpeed;
        mediaTimelineChanged();
    }
    // the speed changed: carry on from where the old speed got to
    on_MediaSpeedChanged: _anchorTo(mediaPositionNow())
    function _readMediaPosition() {
        const p = _mediaPlayer;
        // the player has no position while its length is gone (it reads 0): keep counting
        if (_lengthLost()) {
            _anchorTo(mediaPositionNow());
            return;
        }
        _anchorTo(p && p.positionSupported ? p.position : 0);
    }
    Connections {
        target: root._mediaPlayer
        ignoreUnknownSignals: true
        // a report from the player (Seeked, a re-read, our own seek): Quickshell's value is fresh right now
        function onPositionChanged() {
            root._readMediaPosition();
        }
        function onPostTrackChanged() {
            root._readMediaPosition();
        }
    }
    on_MediaPlayerChanged: {
        _readMediaPosition();
        if (_mediaPlayer && _mediaPlayer.isPlaying)
            _mediaLast = _mediaPlayer.dbusName;
    }

    // ---- the music's real levels, for the bars (cava) ----
    // mediaLevels: one 0-1 level per band, low to high (as many bands as the most bars shown anywhere),
    // mediaLevelsLive: they're flowing (cava installed and running). cava (a separate program) listens to
    // what PipeWire plays, only while music plays and a MediaBars is on screen (each one counts itself in
    // mediaLevelUsers), media.bars.realSound on. Without cava the bars fall back to their own dance.
    readonly property var mediaLevels: _mediaLevels
    readonly property bool mediaLevelsLive: levelStream.running && _mediaLevels.length > 0
    property var _mediaLevels: []
    property int mediaLevelUsers: 0
    // cava missing or failing: the bars dance on their own until the next start (no retry loop)
    property bool _cavaMissing: false
    readonly property bool _levelsWanted: mediaLevelUsers > 0 && media.playing && Config.media.bars.realSound
    // a short gap with no bars on screen (the music in the notch covered by a pop-up for a moment) keeps cava
    // running: it stops media.bars.stopDelay after the last one goes
    property bool _levelsOn: false
    on_LevelsWantedChanged: {
        if (_levelsWanted) {
            levelStop.stop();
            if (!_levelsOn)
                _cavaMissing = false; // installed since? one cheap check per start
            _levelsOn = true;
        } else
            levelStop.restart();
    }
    Timer {
        id: levelStop
        interval: Config.media.bars.stopDelay
        onTriggered: {
            root._levelsOn = false;
            root._mediaLevels = [];
        }
    }
    readonly property int mediaLevelBands: Math.max(Config.media.bars.count, Config.nowPlaying.count)
    readonly property string _cavaConfig: ["[general]", "bars = " + mediaLevelBands, "framerate = " + Config.media.bars.framerate, "autosens = 1", "lower_cutoff_freq = " + Config.media.bars.lowFrequency, "higher_cutoff_freq = " + Config.media.bars.highFrequency, "[input]", "method = pulse", "source = auto", "[output]", "method = raw", "raw_target = /dev/stdout", "data_format = ascii", "ascii_max_range = 1000", "bar_delimiter = 59", "frame_delimiter = 10", "channels = mono", "mono_option = average", "[smoothing]", "noise_reduction = " + Config.media.bars.smoothing, ""].join("\n")
    Process {
        id: levelStream
        // Fedora's cava has no PipeWire input: it listens through PipeWire's PulseAudio side (the default
        // output's monitor). Exit 127 = no cava.
        command: ["bash", "-c", "command -v cava >/dev/null || exit 127; exec cava -p <(printf '%s' \"$1\")", "cava", root._cavaConfig]
        running: root._levelsOn && !root._cavaMissing
        stdout: SplitParser {
            onRead: line => {
                const parts = line.split(";");
                const levels = [];
                for (const v of parts)
                    if (v !== "")
                        levels.push(Math.min(1, Number(v) / 1000));
                root._mediaLevels = levels;
            }
        }
        // ended while still wanted (no cava, a config cava rejects, the sound server restarting): fall back
        // to the dance until music starts again or the bars come back
        onExited: code => {
            root._mediaLevels = [];
            if (!root._levelsOn)
                return; // we stopped it
            root._cavaMissing = true;
            if (code !== 15) // 15 = terminated (the shell reloading)
                console.warn("cava stopped (exit " + code + "): the music bars dance on their own until the next start");
        }
    }

    function mediaPlayPause() {
        const p = _mediaPlayer;
        if (p && p.canTogglePlaying)
            p.togglePlaying();
    }
    function mediaNext() {
        const p = _mediaPlayer;
        if (p && p.canGoNext)
            p.next();
    }
    function mediaPrevious() {
        const p = _mediaPlayer;
        if (p && p.canGoPrevious)
            p.previous();
    }
    // seconds from the start of the track
    function mediaSeek(seconds) {
        const p = _mediaPlayer;
        if (!p || !media.canSeek)
            return;
        // Quickshell then reports the new position (positionChanged), which moves the anchor
        p.position = Math.max(0, Math.min(p.lengthSupported ? p.length : seconds, seconds));
    }

    // the cover's color (ColorQuantizer, off the main thread, once per cover): the brightest of a few
    // average colors, lifted so it reads on black. media.accent.fallback without a cover.
    readonly property color mediaColor: {
        const cs = artColors.colors || [];
        let best = null, score = -1;
        for (const c of cs) {
            // saturated and bright wins over grey or dark
            const s = c.hsvSaturation * Config.media.accent.saturationWeight + c.hsvValue;
            if (s > score) {
                score = s;
                best = c;
            }
        }
        if (!best || !media.artUrl.startsWith("file://"))
            return Config.media.accent.fallback;
        return Qt.hsva(best.hsvHue, Math.min(1, best.hsvSaturation * Config.media.accent.saturate), Math.max(Config.media.accent.minBrightness, best.hsvValue), 1);
    }
    ColorQuantizer {
        id: artColors
        // local covers only (ColorQuantizer can't fetch https: those use the fallback)
        source: root.media.artUrl.startsWith("file://") ? root.media.artUrl : ""
        depth: Config.media.accent.depth
        rescaleSize: Config.media.accent.sampleSize
    }

    property string _mediaLast: ""
    // the music's own window is in front (Activity then keeps it out of the notch: you're looking at it).
    // The player's app (its desktop entry / name) against the focused window's app id; for a browser
    // (nowPlaying.browsers) the playing tab must be the one in front too: MPRIS doesn't say which tab
    // plays, but the window's title is the active tab's: it holds the track ("Gemstone - YouTube"), or the
    // name of a music site (nowPlaying.musicSites: YouTube Music's tab is often just "YouTube Music").
    // Anything else: the notch keeps showing it.
    readonly property bool mediaFocused: {
        const p = _mediaPlayer;
        const id = Niri.appKey(Niri.focusedAppId);
        if (!p || id === "")
            return false;
        const names = [p.desktopEntry, Niri.lastPart(p.desktopEntry), p.identity].map(Niri.appKey).filter(n => n.length > 1);
        const sameApp = names.some(n => n === id || n === Niri.appKey(Niri.lastPart(Niri.focusedAppId)) || (n.length > 2 && id.includes(n)));
        if (!sameApp)
            return false;
        const browser = Config.nowPlaying.browsers.some(b => id.includes(Niri.appKey(b)) || names.includes(Niri.appKey(b)));
        if (!browser)
            return true;
        const title = Niri.focusedTitle.toLowerCase();
        const track = (p.trackTitle || "").trim().toLowerCase();
        return (track !== "" && title.includes(track)) || Config.nowPlaying.musicSites.some(s => s !== "" && title.includes(s.toLowerCase()));
    }
    readonly property var _mediaPlayer: {
        const ps = Mpris.players.values;
        const playing = ps.find(p => p.isPlaying);
        if (playing)
            return playing;
        // one with a track first: a player left with no track (a closed tab's) never hides the one that has one
        const titled = p => (p.trackTitle || "") !== "";
        return ps.find(p => p.dbusName === _mediaLast && titled(p)) || ps.find(titled) || ps.find(p => p.dbusName === _mediaLast) || null;
    }
    // remember which one played last, so pausing it keeps it shown (not another paused one)
    Connections {
        target: root._mediaPlayer
        ignoreUnknownSignals: true
        function onIsPlayingChanged() {
            if (root._mediaPlayer && root._mediaPlayer.isPlaying)
                root._mediaLast = root._mediaPlayer.dbusName;
        }
    }
    // ==========================================
}
