pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

import ".."

// Sound: the output (Pipewire's default sink: volume, mute, which device, headphones), the microphone,
// who is recording (micUsers), the outputs to choose from, and the shell's own sounds (playSound).
Singleton {
    id: root

    // SOUNDS
    // ==========================================

    // play one of assets/sounds (a short WAV) through PipeWire, at sounds.volume; one short detached
    // process per sound (they're rare: notifications and alerts). Muted output: nothing to play.
    function playSound(file) {
        if (!file || audio.muted)
            return;
        const path = Desktop.shellFile("assets/sounds/" + file);
        Quickshell.execDetached(["pw-play", "--volume", String(Config.sounds.volume), path]);
    }

    // ==========================================
    // AUDIO OUTPUT
    // ==========================================

    // audio: {
    //   connectedDevice: string  "" when playing through the built-in speakers,
    //   ready: bool              there is an output to control,
    //   volume: real             0 - volume.max (1 = 100 %),
    //   muted: bool,
    //   micReady: bool, micMuted: bool   default input (microphone)
    // }
    readonly property var audio: {
        const sink = Pipewire.defaultAudioSink;
        const src = Pipewire.defaultAudioSource;
        const out = sink && sink.audio ? sink.audio : null;
        const mic = src && src.audio ? src.audio : null;
        return {
            "connectedDevice": _audioExternalName,
            "ready": out !== null,
            "volume": out ? _level(out) : 0,
            "muted": out ? out.muted : false,
            "micReady": mic !== null,
            "micMuted": mic ? mic.muted : false
        };
    }
    property string _audioExternalName: ""

    // volume/mute are only live on nodes that are tracked
    PwObjectTracker {
        objects: [Pipewire.defaultAudioSink, Pipewire.defaultAudioSource]
    }

    // ---- who's recording: the apps with an audio input stream open (a call, a recorder), like Apple's orange
    // mic capsule. Pipewire tells us when streams come and go (no polling); names from the stream's
    // application.name (tracked, or a stream's properties stay empty), micInUse.ignore left out (our own
    // sound bars' cava listens all the time music plays). Replaced only when the list of names changes.
    property var micUsers: []
    readonly property var _inputStreams: Pipewire.nodes.values.filter(n => n.isStream && !n.isSink && n.audio)
    PwObjectTracker {
        objects: root._inputStreams
    }
    function _streamName(n) {
        const p = n.properties || {};
        return p["application.name"] || p["application.process.binary"] || n.description || n.name || "";
    }
    readonly property string _micUsersSignature: {
        const ignore = (Config.micInUse.ignore || []).map(s => s.toLowerCase());
        const names = [];
        for (const n of _inputStreams) {
            const p = n.properties || {};
            const name = _streamName(n);
            const keys = [name, p["application.process.binary"] || "", n.name || ""].map(s => s.toLowerCase());
            if (name === "" || keys.some(k => k !== "" && ignore.indexOf(k) >= 0) || names.indexOf(name) >= 0)
                continue;
            names.push(name);
        }
        return JSON.stringify(names.sort());
    }
    on_MicUsersSignatureChanged: micUsers = JSON.parse(_micUsersSignature)

    // A node's volume = its loudest channel. Pipewire's `volume` is the channels' average, and setting
    // it gives every channel the same level: that erased the left / right balance set in the settings
    // app (and the average sinks as the balance moves). So read the loudest channel, and change the
    // volume by scaling every channel, which keeps the balance.
    function _level(a) {
        const vs = a.volumes || [];
        return vs.length ? Math.max(...vs) : a.volume;
    }
    function _setLevel(a, v) {
        const vs = a.volumes || [];
        const top = vs.length ? Math.max(...vs) : 0;
        if (vs.length > 1 && top > 0)
            a.volumes = vs.map(c => c * v / top);
        else
            a.volume = v;
    }

    // set the output volume (1 = 100 %), clamped to 0 - volume.max. Returns false if it was already
    // at that limit (nothing to change), so the caller can show the "hit the end" bounce.
    function setVolume(v) {
        const sink = Pipewire.defaultAudioSink;
        if (!sink || !sink.audio)
            return false;
        const target = Math.max(0, Math.min(Config.volume.max, v));
        const changed = Math.abs(target - _level(sink.audio)) > 0.0005;
        if (changed)
            _setLevel(sink.audio, target);
        if (Config.volume.unmuteOnChange && sink.audio.muted && target > 0)
            sink.audio.muted = false;
        return changed;
    }
    // one step up (+1) or down (-1), snapped to the step grid
    function changeVolume(direction) {
        const step = Config.volume.step;
        return setVolume((Math.round(audio.volume / step) + direction) * step);
    }
    function toggleMute() {
        const sink = Pipewire.defaultAudioSink;
        if (sink && sink.audio)
            sink.audio.muted = !sink.audio.muted;
    }
    function toggleMicMute() {
        const src = Pipewire.defaultAudioSource;
        if (src && src.audio)
            src.audio.muted = !src.audio.muted;
    }

    // the outputs sound can go to (quick settings' list under the volume): [{ name, description, active }],
    // the one in use first. Plain values: setAudioOutput looks the node up again by name.
    readonly property var audioOutputs: {
        const def = Pipewire.defaultAudioSink;
        const list = Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio).map(n => ({
                    "name": n.name,
                    "description": n.description || n.nickname || n.name,
                    "active": !!def && def.name === n.name
                }));
        list.sort((a, b) => (b.active - a.active) || a.description.localeCompare(b.description));
        return list;
    }
    function setAudioOutput(name) {
        const node = Pipewire.nodes.values.find(n => n.name === name && n.isSink && !n.isStream);
        if (node)
            Pipewire.preferredDefaultAudioSink = node;
    }

    // Pipewire doesn't expose the sink's active port (speaker vs headphone jack), so ask pactl,
    // only when something changes (pactl subscribe below), debounced
    Process {
        id: getAudioSinks
        command: ["pactl", "--format=json", "list", "sinks"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const sinks = JSON.parse(text);
                    const def = Pipewire.defaultAudioSink;
                    const sink = def ? sinks.find(s => s.name === def.name) : null;
                    if (!sink) {
                        root._audioExternalName = "";
                        return;
                    }
                    const port = (sink.ports || []).find(p => p.name === sink.active_port);
                    const portName = String(sink.active_port || "").toLowerCase();
                    const isBluetooth = sink.name.startsWith("bluez_");
                    const isUsb = sink.name.startsWith("alsa_output.usb");
                    const isWiredPort = /headphone|headset|lineout|hdmi|displayport/.test(portName);

                    if (isBluetooth || isUsb)
                        root._audioExternalName = sink.description || sink.name;
                    else if (isWiredPort)
                        root._audioExternalName = (port && port.description) || sink.description || "Headphones";
                    else
                        root._audioExternalName = "";
                } catch (e) {
                    console.warn("Sys: failed to parse pactl sinks:", e);
                }
            }
        }
    }
    // bursts of events (a plug-in fires several) trigger a single refresh
    Timer {
        id: audioRefresh
        interval: Config.system.audioDebounce
        onTriggered: getAudioSinks.running = true
    }
    Connections {
        target: Pipewire
        function onDefaultAudioSinkChanged() {
            audioRefresh.restart();
        }
    }
    // sink / server events: plugging a jack, a Bluetooth headset connecting...
    Process {
        id: audioEvents
        command: ["pactl", "subscribe"]
        running: true
        stdout: SplitParser {
            onRead: line => {
                if (line.indexOf(" on sink #") !== -1 || line.indexOf(" on server") !== -1)
                    audioRefresh.restart();
            }
        }
        // the stream ends if PipeWire restarts: start it again, and re-check since events were missed
        onExited: audioEventsRestart.start()
    }
    Timer {
        id: audioEventsRestart
        interval: Config.system.restartDelay
        onTriggered: {
            audioEvents.running = true;
            audioRefresh.restart();
        }
    }

    // ==========================================
}
