pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Networking

import ".."

// Wi-Fi (Quickshell.Networking): the state the bar shows (on, connected, bars, name), the nearby networks
// while a panel scans (wifiScan), connecting with a password, turning the radio on and off.
Singleton {
    id: root

    // WI-FI
    // ==========================================

    // wifi: { enabled: bool, connected: bool, ssid: string, name: string, bars: int 0-3 (0 = no signal) }
    readonly property var wifi: ({
            "enabled": !!Networking.wifiEnabled,
            "connected": _wifiActive !== null,
            "ssid": _wifiActive ? (_wifiActive.ssid || _wifiActive.name || "") : "",
            "name": _wifiActive ? (_wifiActive.name || "") : "",
            "bars": _wifiBars
        })
    // signal bars of the current connection. Its own int, so `wifi` (a new object, which always notifies)
    // is rebuilt only when the bar count changes, not each time NetworkManager updates the strength
    // (the active network can be half gone while NetworkManager swaps it: its strength read as nothing and
    // the int got undefined, a warning; anything not a number counts as no signal)
    readonly property int _wifiBars: {
        const s = _wifiActive ? Number(_wifiActive.signalStrength) : 0;
        const q = isNaN(s) ? 0 : s * 100;
        return q > 66 ? 3 : q > 33 ? 2 : q > 0 ? 1 : 0;
    }

    // Nearby networks, for the Wi-Fi panel. Scanning (and this list) only runs while something sets
    // wifiScan (the panel, while it's open): no radio scans the rest of the time.
    // wifiNetworks: [{ name, level: int 0 to idle.wifi.icons.length - 1 (signal bars), secure: bool,
    //                  known: bool (saved), connected: bool, connecting: bool, failed: bool (last attempt failed) }]
    // Same-name access points are merged (strongest kept). Order: connected, saved, then bars, then name, so
    // signal noise doesn't shuffle the rows. The list is only replaced when something shown changes:
    // signal strength moves several times a second while scanning, and each new list rebuilds every row.
    property bool wifiScan: false
    Binding {
        when: root._wifiDevice !== null
        target: root._wifiDevice
        property: "scannerEnabled"
        value: root.wifiScan
    }
    property var wifiNetworks: []
    property string _wifiSignature: ""
    readonly property var _wifiScanned: {
        if (!wifiScan || !_wifiDevice || !_wifiDevice.networks)
            return [];
        const levels = Config.bar.wifi.icons.length;
        const byName = {};
        for (const n of _wifiDevice.networks.values) {
            if (!n.name)
                continue;
            const strength = n.signalStrength;
            const item = {
                "name": n.name,
                "strength": strength,
                "level": Math.max(0, Math.min(levels - 1, Math.floor(strength * levels))),
                "secure": n.security !== WifiSecurityType.Open && n.security !== WifiSecurityType.Owe,
                "known": n.known,
                "connected": n.connected,
                "connecting": n.state === ConnectionState.Connecting,
                "failed": n.name === _wifiFailed
            };
            const old = byName[n.name];
            if (!old || item.connected || (!old.connected && strength > old.strength))
                byName[n.name] = item;
        }
        const rank = n => n.connected ? 2 : n.known ? 1 : 0;
        return Object.values(byName).sort((a, b) => rank(b) - rank(a) || b.level - a.level || a.name.localeCompare(b.name));
    }
    on_WifiScannedChanged: {
        const shown = _wifiScanned.map(n => ({
                    "name": n.name,
                    "level": n.level,
                    "secure": n.secure,
                    "known": n.known,
                    "connected": n.connected,
                    "connecting": n.connecting,
                    "failed": n.failed
                }));
        const signature = JSON.stringify(shown);
        if (signature === _wifiSignature)
            return;
        _wifiSignature = signature;
        wifiNetworks = shown;
    }
    // the live network object for a name: the connected one, else the strongest
    function _wifiNetwork(name) {
        if (!_wifiDevice || !_wifiDevice.networks)
            return null;
        let best = null;
        for (const n of _wifiDevice.networks.values) {
            if (n.name !== name)
                continue;
            if (n.connected)
                return n;
            if (!best || n.signalStrength > best.signalStrength)
                best = n;
        }
        return best;
    }

    function setWifiEnabled(on) {
        Networking.wifiEnabled = on;
    }
    // name: a network's name from wifiNetworks. psk: password for a secured network ("" = use the saved one)
    function connectWifi(name, psk) {
        const network = _wifiNetwork(name);
        if (!network)
            return;
        _wifiFailed = "";
        _wifiPending = network;
        if (psk)
            network.connectWithPsk(psk);
        else
            network.connect();
    }
    // name of the network whose last connection attempt failed ("" = none)
    property string _wifiFailed: ""
    property var _wifiPending: null
    Connections {
        target: root._wifiPending
        ignoreUnknownSignals: true
        function onConnectionFailed(reason) {
            root._wifiFailed = root._wifiPending ? root._wifiPending.name : "";
        }
    }

    readonly property var _wifiDevice: {
        const devs = Networking.devices ? Networking.devices.values : [];
        return devs.find(d => d.type === DeviceType.Wifi) || null;
    }
    readonly property var _wifiActive: {
        if (!_wifiDevice || !_wifiDevice.networks)
            return null;
        return _wifiDevice.networks.values.find(n => n.connected) || null;
    }

    // ==========================================
}
