pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

import ".."

// The battery (UPower's display device) and the power profile: the one battery color, the time left / to
// full, battery saver (the user's only power choice) and the automatic performance boost on the charger.
Singleton {
    id: root

    // ==========================================
    // BATTERY + POWER PROFILE
    // ==========================================

    // battery: {
    //   ready: bool          UPower has reported (before that, the other values are placeholders),
    //   percentage: int 0-100, level: real 0-1,
    //   charging: bool       plugged in and charging or full,
    //   full: bool           UPower says fully charged (often below 100 % with a charge limit),
    //   profile: string      "powerSaver" | "balanced" | "performance" (performance only comes by itself:
    //                        plugged in above battery.autoPerformance.above, see _applyPowerProfile),
    //   saver: bool          battery saver is on (the one power choice left to the user),
    //   color: color         the one battery color used everywhere (the bar's icon too, unless bar.battery.colored is off):
    //                        charging > battery saver > low (bar.battery.dangerLevel, not charging) > normal
    //   low: bool            below bar.battery.dangerLevel and not charging
    // }
    readonly property var battery: {
        const dev = UPower.displayDevice;
        const ready = dev && dev.ready;
        const state = ready ? dev.state : UPowerDeviceState.Unknown;
        const charging = state === UPowerDeviceState.Charging || state === UPowerDeviceState.FullyCharged;
        const level = ready ? Math.max(0, Math.min(1, dev.percentage)) : 0;
        const percentage = Math.round(level * 100);
        const profile = PowerProfiles.profile === PowerProfile.PowerSaver ? "powerSaver" : PowerProfiles.profile === PowerProfile.Performance ? "performance" : "balanced";
        const low = !charging && percentage <= Config.bar.battery.dangerLevel;
        const c = Config.colors;
        return {
            "ready": !!ready,
            "level": level,
            "percentage": percentage,
            "charging": charging,
            "full": state === UPowerDeviceState.FullyCharged,
            "profile": profile,
            "saver": profile === "powerSaver",
            "color": charging ? c.charging : profile === "powerSaver" ? c.powerSaver : low ? c.danger : c.balanced,
            "low": low
        };
    }

    // seconds until the battery is full while charging, to the minute (0 = not charging / unknown yet). Its
    // own int: UPower refines the estimate every few seconds, and the `battery` object (a new object, which
    // always notifies) would be rebuilt each time
    readonly property int batteryTimeToFull: {
        const dev = UPower.displayDevice;
        if (!dev || !dev.ready || dev.state !== UPowerDeviceState.Charging)
            return 0;
        return Math.round(dev.timeToFull / 60) * 60;
    }
    // same, seconds until the battery is empty while discharging (0 = charging / unknown yet)
    readonly property int batteryTimeToEmpty: {
        const dev = UPower.displayDevice;
        if (!dev || !dev.ready || dev.state !== UPowerDeviceState.Discharging)
            return 0;
        return Math.round(dev.timeToEmpty / 60) * 60;
    }

    // battery saver on / off; off hands the profile back to the automatic choice below
    function setPowerSaver(on) {
        if (on)
            _setProfile(PowerProfile.PowerSaver);
        else
            _setProfile(_wantPerformance ? PowerProfile.Performance : PowerProfile.Balanced);
    }
    // the automatic profile (2026-12-01, the user: "perf mode turn on automatically when plugged in and above
    // 50"): performance while on the charger above battery.autoPerformance.above %, balanced otherwise. Battery
    // saver, when on, is left alone. Only acts when the wish changes (plugging in, crossing the level) or once
    // UPower is ready: a binding on two values, nothing polls
    readonly property bool _wantPerformance: {
        const dev = UPower.displayDevice;
        return Config.battery.autoPerformance.enabled && !!dev && dev.ready && !UPower.onBattery && Math.round(dev.percentage * 100) > Config.battery.autoPerformance.above;
    }
    // ready = UPower has the battery AND power-profiles-daemon has answered: PowerProfiles has no ready flag
    // and reads Balanced until then (acting earlier turned a running battery saver off at startup, caught in
    // a test copy). hasPerformanceProfile arrives with the daemon's first answer; without a performance
    // profile there's nothing to switch to anyway
    readonly property bool _powerReady: !!UPower.displayDevice && UPower.displayDevice.ready && PowerProfiles.hasPerformanceProfile
    // settled first: right after startup UPower's onBattery reads true for a moment after the battery is ready
    // (a test copy switched to balanced, then would have switched back)
    on_WantPerformanceChanged: powerSettle.restart()
    on_PowerReadyChanged: powerSettle.restart()
    Timer {
        id: powerSettle
        interval: Config.battery.autoPerformance.settle
        onTriggered: root._applyPowerProfile()
    }
    function _applyPowerProfile() {
        if (!_powerReady || !Config.battery.autoPerformance.enabled || PowerProfiles.profile === PowerProfile.PowerSaver)
            return;
        _setProfile(_wantPerformance ? PowerProfile.Performance : PowerProfile.Balanced);
    }
    function _setProfile(p) {
        if (p === PowerProfile.Performance && !PowerProfiles.hasPerformanceProfile)
            p = PowerProfile.Balanced;
        if (PowerProfiles.profile !== p)
            PowerProfiles.profile = p;
    }
}
