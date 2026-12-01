pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth as Qs

import ".."

// Bluetooth (Quickshell.Bluetooth, imported as Qs: this file's own name is Bluetooth): the adapter's state,
// the devices while a panel discovers (bluetoothScan), connecting (with retries) and disconnecting.
Singleton {
    id: root

    // BLUETOOTH
    // ==========================================

    // bluetooth: {
    //   available: bool       there is a Bluetooth adapter,
    //   enabled: bool         it's on,
    //   connected: bool       at least one device is connected,
    //   name: string          the first connected device ("" = none), count: int (connected devices),
    //   audioConnected: bool  a connected device is headphones / a speaker,
    //   otherConnected: bool  a connected device is something else (mouse, keyboard, phone...)
    // }
    readonly property var bluetooth: {
        const a = _btAdapter;
        const on = !!a && a.enabled;
        const connected = on ? a.devices.values.filter(d => d.connected) : [];
        const audio = connected.filter(d => _btKind(d.icon) === "headphones" || _btKind(d.icon) === "speaker");
        return {
            "available": !!a,
            "enabled": on,
            "connected": connected.length > 0,
            "name": connected.length > 0 ? connected[0].name : "",
            "count": connected.length,
            "audioConnected": audio.length > 0,
            "otherConnected": connected.length > audio.length
        };
    }

    // Devices, for the Bluetooth panel. Discovery (looking for new devices, and this list) only runs while
    // something sets bluetoothScan (the panel, while it's open): the radio doesn't search the rest of the time.
    // bluetoothDevices: [{ address, name, kind: "headphones"|"speaker"|"mouse"|"keyboard"|"gamepad"|"phone"|
    //                      "computer"|"other", paired: bool (saved), connected: bool, busy: "" | "connecting" |
    //                      "disconnecting" | "pairing", failed: bool (last attempt failed),
    //                      battery: int 0-100 (-1 = unknown) }]
    // Order: connected, paired, then name. Devices without a name are left out unless paired (most are
    // anonymous BLE beacons). Only replaced when something shown changes.
    property bool bluetoothScan: false
    Binding {
        when: root.bluetoothScan && root._btAdapter !== null && root._btAdapter.enabled
        target: root._btAdapter
        property: "discovering"
        value: true
    }
    property var bluetoothDevices: []
    property string _btSignature: ""
    readonly property var _btScanned: {
        const a = _btAdapter;
        if (!bluetoothScan || !a || !a.enabled)
            return [];
        const out = [];
        for (const d of a.devices.values) {
            if (!d.paired && (d.deviceName || "") === "")
                continue;
            const pending = _btPending === d;
            out.push({
                "address": d.address,
                "name": d.name || d.address,
                "kind": _btKind(d.icon),
                "paired": d.paired,
                "connected": d.connected,
                "busy": d.pairing || (pending && _btStep === "pair") ? "pairing" : d.state === Qs.BluetoothDeviceState.Connecting || pending ? "connecting" : d.state === Qs.BluetoothDeviceState.Disconnecting ? "disconnecting" : "",
                "failed": d.address === _btFailed,
                "battery": d.batteryAvailable ? Math.round(d.battery * 100) : -1
            });
        }
        const rank = d => d.connected ? 2 : d.paired ? 1 : 0;
        return out.sort((x, y) => rank(y) - rank(x) || x.name.localeCompare(y.name));
    }
    on_BtScannedChanged: {
        const signature = JSON.stringify(_btScanned);
        if (signature === _btSignature)
            return;
        _btSignature = signature;
        bluetoothDevices = _btScanned;
    }

    function setBluetoothEnabled(on) {
        if (_btAdapter)
            _btAdapter.enabled = on;
    }
    // address: a device's address from bluetoothDevices. A saved device connects; a new one is paired first,
    // then trusted (so it can reconnect by itself later) and connected.
    function connectBluetooth(address) {
        const d = _btDevice(address);
        if (!d || d.connected)
            return;
        _btFailed = "";
        _btSawConnecting = false;
        _btPending = d;
        btAttempt.restart();
        if (d.paired) {
            _btStep = "connect";
            d.connect();
        } else {
            _btStep = "pair";
            d.pair();
        }
    }
    function disconnectBluetooth(address) {
        const d = _btDevice(address);
        if (!d)
            return;
        if (_btPending === d)
            _btDone("");
        d.disconnect();
    }

    // the attempt in progress: the live device, and "pair" or "connect"
    property var _btPending: null
    property string _btStep: ""
    property bool _btSawConnecting: false
    // address of the device whose last attempt failed ("" = none)
    property string _btFailed: ""
    function _btDone(failedAddress) {
        btAttempt.stop();
        _btFailed = failedAddress;
        _btPending = null;
        _btStep = "";
    }
    Connections {
        target: root._btPending
        ignoreUnknownSignals: true
        function onPairedChanged() {
            const d = root._btPending;
            if (!d.paired || root._btStep !== "pair")
                return;
            d.trusted = true;
            root._btStep = "connect";
            root._btSawConnecting = false;
            d.connect();
        }
        function onPairingChanged() {
            const d = root._btPending;
            if (!d.pairing && !d.paired && root._btStep === "pair")
                root._btDone(d.address);
        }
        function onConnectedChanged() {
            if (root._btPending.connected)
                root._btDone("");
        }
        function onStateChanged() {
            const d = root._btPending;
            if (d.state === Qs.BluetoothDeviceState.Connecting)
                root._btSawConnecting = true;
            else if (d.state === Qs.BluetoothDeviceState.Disconnected && root._btSawConnecting && root._btStep === "connect")
                root._btDone(d.address);
        }
    }
    // no answer in time (device out of range, asleep): give up on it
    Timer {
        id: btAttempt
        interval: Config.bluetooth.attemptTimeout
        onTriggered: {
            const d = root._btPending;
            if (!d)
                return;
            if (root._btStep === "pair")
                d.cancelPair();
            root._btDone(d.connected ? "" : d.address);
        }
    }

    readonly property var _btAdapter: Qs.Bluetooth.defaultAdapter
    function _btDevice(address) {
        return _btAdapter ? _btAdapter.devices.values.find(d => d.address === address) || null : null;
    }
    // BlueZ's icon name ("audio-headset", "input-mouse"...) -> the kinds the panel has icons for
    function _btKind(icon) {
        const i = icon || "";
        if (/^audio-head/.test(i))
            return "headphones";
        if (/^audio-/.test(i))
            return "speaker";
        if (i === "input-mouse" || i === "input-tablet")
            return "mouse";
        if (i === "input-keyboard")
            return "keyboard";
        if (i === "input-gaming")
            return "gamepad";
        if (i === "phone")
            return "phone";
        if (i === "computer")
            return "computer";
        return "other";
    }

    // ==========================================
}
