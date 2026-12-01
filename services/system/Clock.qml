pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

import ".."

// The time (a minute clock, seconds only while something asks: timeSeconds), the 12 / 24-hour choice,
// dates for labels (today / yesterday) and the calendar's months and weekday names.
Singleton {
    id: root

    // ==========================================
    // CLOCK
    // ==========================================

    // current date/time. Ticks once a minute; once a second only while something needs seconds: the bar's
    // clock format shows them, or a component sets timeSeconds.
    // (clock.date is briefly undefined while the shell reloads)
    readonly property date time: clock.date ? clock.date : new Date()
    // a moment saved as ms since 1970 (a notification's arrival), written with a Qt date format
    function formatStamp(ms, format) {
        return Qt.formatDateTime(new Date(ms), format);
    }
    property bool timeSeconds: false
    SystemClock {
        id: clock
        precision: root.timeSeconds || /s/.test((hour24 ? Config.bar.clock.timeFormat : Config.bar.clock.timeFormat12h) + Config.bar.clock.dateFormat) ? SystemClock.Seconds : SystemClock.Minutes
    }

    // 24-hour clock or not, for every clock in the island: the system's choice (gsettings clock-format,
    // what the settings app and GTK apps use) while time.followSystemClock is on, else time.hour24
    readonly property bool hour24: Config.time.followSystemClock && Desktop.clockFormat ? Desktop.clockFormat !== "12h" : Config.time.hour24

    // ---- calendar: a month as weeks of days, `offset` months from today's (the calendar dropdown) ----
    // { title (calendar.titleFormat), weeks: [{ number (ISO week), days: [{ day, inMonth, today }] }] }.
    // Depends on the date (_today), not on `time`.
    function calendarMonth(offset) {
        const [y, m, d] = _today.split("-").map(Number);
        const first = new Date(y, m - 1 + offset, 1);
        const start = new Date(first.getFullYear(), first.getMonth(), 1 - ((first.getDay() - Config.time.weekStart + 7) % 7));
        const weeks = [];
        for (let w = 0; w < 6; w++) {
            const days = [];
            for (let i = 0; i < 7; i++) {
                const day = new Date(start.getFullYear(), start.getMonth(), start.getDate() + w * 7 + i);
                days.push({
                    "day": day.getDate(),
                    "inMonth": day.getMonth() === first.getMonth(),
                    "today": day.getFullYear() === y && day.getMonth() === m - 1 && day.getDate() === d
                });
            }
            const thursday = new Date(Date.UTC(start.getFullYear(), start.getMonth(), start.getDate() + w * 7 + 3));
            thursday.setUTCDate(thursday.getUTCDate() + 4 - (thursday.getUTCDay() || 7));
            const yearStart = new Date(Date.UTC(thursday.getUTCFullYear(), 0, 1));
            // a sixth row only when the month reaches it
            if (w === 5 && !days.some(x => x.inMonth))
                break;
            weeks.push({ "number": Math.ceil(((thursday - yearStart) / 86400000 + 1) / 7), "days": days });
        }
        return { "title": Qt.formatDate(first, Config.time.titleFormat), "weeks": weeks };
    }
    // the weekday names in the calendar's order (calendar headers), from Config.time.weekStart
    function weekdayNames(format) {
        const names = [];
        for (let i = 0; i < 7; i++)
            names.push(Qt.formatDate(new Date(2024, 0, 7 + (Config.time.weekStart + i) % 7), format));   // 2024-01-07 was a Sunday
        return names;
    }

    // today, "yyyy-MM-dd": what date-only things depend on (not `time`, which may tick every second)
    readonly property string _today: Qt.formatDate(time, "yyyy-MM-dd")
    // today's date, "yyyy-MM-dd" (changes once a day; for "Today" / "Yesterday" labels), and yesterday's
    readonly property string today: _today
    readonly property string yesterday: {
        const [y, m, d] = _today.split("-").map(Number);
        return Qt.formatDate(new Date(y, m - 1, d - 1), "yyyy-MM-dd");
    }
    // ==========================================
}
