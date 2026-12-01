pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "system" as Sys

// Single source of every tweakable value.
//
//   config/schema.json  describes each setting (section, label, description, type, range, default).
//                       Read-only; the shell takes its defaults from it.
//   config/config.jsonc  the user's values. May be partial: anything missing falls back to the
//                       schema default. JSON with comments and trailing commas allowed: the shipped file
//                       lists every setting commented out (= its default). Watched, so edits apply live.
//
// Components read values as  Config.<section>.<key>  (e.g. Config.island.color).
Singleton {
    id: root

    // ---- merged values (defaults from the schema, overridden by config.jsonc) ----
    property var data: build(userFile.text(), schemaFile.text())

    readonly property var font: data.font
    // the shell's own font, shipped in assets/fonts (font.bundled, Allo; SIL Open Font License): registered
    // for this process when the config is first read, before any text asks for it, so the island looks
    // the same on every computer, with or without the font installed
    FontLoader {
        source: root.font && root.font.bundled ? Qt.resolvedUrl("../assets/fonts/" + root.font.bundled) : ""
    }
    // colors, with the accent replaced by the system's (see _withAccent)
    readonly property var colors: _withAccent(data.colors)
    // colors.followSystemAccent: the desktop's accent name (systemAccent) looked up in colors.systemAccents
    // replaces colors.accent, when the system has one
    function _withAccent(c) {
        const own = c.followSystemAccent && c.systemAccents ? c.systemAccents[systemAccent] : "";
        return own ? Object.assign({}, c, { "accent": own }) : c;
    }
    // the desktop's accent name ("blue", "teal"... gsettings accent-color), set by Sys; "" = none known
    property string systemAccent: ""

    // ---- the glass ----
    // One look, no light theme (2026-11-25, the user: "no light theme. only a single glass like ui. it's
    // readable like that"): the dropdowns and the notification cards are frosted glass in colors.glass,
    // whatever the desktop's color scheme. The bar's icons stay white and the notch stays black.
    readonly property var theme: colors.glass
    // the font's variable axes for a text of `pixelSize` and `weight`: its roundness (font.roundness), its
    // weight, and its optical size (Allo draws small text sturdier and big text finer; font.opticalSize).
    // The bundled font is one variable file, which Qt registers at its default weight only: every text
    // sets its axes (StyledText, the TextInputs).
    function axes(pixelSize, weight) {
        const a = {
            "ROND": font.roundness,
            "wght": weight
        };
        if (font.opticalSize)
            a.opsz = Math.max(font.opticalMin, Math.min(font.opticalMax, pixelSize));
        return a;
    }

    readonly property var bar: data.bar
    readonly property var island: data.island
    readonly property var motion: data.motion
    readonly property var activity: data.activity
    readonly property var panel: data.panel
    readonly property var tray: data.tray
    readonly property var battery: data.battery
    readonly property var wifi: data.wifi
    readonly property var bluetooth: data.bluetooth
    readonly property var time: data.time
    readonly property var media: data.media
    readonly property var wallpaper: data.wallpaper
    readonly property var carousel: data.carousel
    readonly property var shelf: data.shelf
    readonly property var quickSettings: data.quickSettings
    readonly property var search: data.search
    readonly property var system: data.system
    readonly property var slider: data.slider
    readonly property var volume: data.volume
    readonly property var brightness: data.brightness
    readonly property var microphone: data.microphone
    readonly property var micInUse: data.micInUse
    readonly property var glass: data.glass
    readonly property var message: data.message
    readonly property var lowBattery: data.lowBattery
    readonly property var charging: data.charging
    readonly property var wifiConnected: data.wifiConnected
    readonly property var headphones: data.headphones
    readonly property var nowPlaying: data.nowPlaying
    readonly property var notifications: data.notifications
    readonly property var screenshot: data.screenshot
    readonly property var goodbye: data.goodbye
    readonly property var sounds: data.sounds
    readonly property var screenCorners: data.screenCorners
    readonly property var dock: data.dock
    readonly property var appIcons: data.appIcons

    // ---- helpers for components ----

    // Apple-style spring { response (s), dampingFraction (0-1, <1 bounces) } -> SpringAnimation values.
    // Qt's SpringAnimation steps every 16 ms with  v += spring*diff - damping*v ;  x += v*0.016
    // so  spring = w^2 * h  and  damping = 2*z*w * h,  with  w = 2pi / response,  h = 0.016.
    function spring(s) {
        const h = 0.016;
        const w = 2 * Math.PI / s.response;
        return {
            "spring": w * w * h,
            "damping": 2 * s.dampingFraction * w * h
        };
    }

    // ---- corners: one size per role (corners.*; the four corner styles were removed on 2026-11-23, the
    // user: "this makes the code clearer") ----
    // Roles: island (the pill-style notch), attached (the notch's bottom corners), flare, pill (100 = always
    // a pill), row (list highlights), menu (dropdowns, cards), tile (pictures), small (keycaps, the floor).
    // Things hugging an edge (badges) follow its corner instead (concentric: the corner minus the gap),
    // never below `small`.
    readonly property var corners: data.corners

    // the notch (island.style "notch": glued to the top edge, flares joining it) or a floating pill
    readonly property bool attached: island.style !== "pill"
    // height of a one-line pop-up in the island (volume, alerts): island.activityHeight
    readonly property real restHeight: island.activityHeight
    // that pop-up's corner (the bottom one in the notch), for what sits against its edge (badges)
    readonly property real restCorner: corner(attached ? "attached" : "island", restHeight)

    // a frosted surface's color (panel.blur: the dropdowns, the notification cards and chips): see-through
    // over niri's blur (widgets/Frost), panel.blur.opacity; opaque with the blur off
    // A smooth curve through points (xs rising), sampled at n evenly spaced x from xs[0] to the last:
    // [[x, y], ...]. Monotone cubic (Fritsch-Carlson): it never overshoots between two points, and its slope
    // has no corners. A gradient drawn through the points themselves (straight between them) shows a faint
    // line at every point, where the slope jumps (Mach bands: the Spotlight field, 2026-12-01).
    function smoothCurve(xs, ys, n) {
        const k = xs.length;
        if (k < 2)
            return [[0, ys[0] || 0], [1, ys[0] || 0]];
        const d = [], m = [];
        for (let i = 0; i < k - 1; i++)
            d.push((ys[i + 1] - ys[i]) / Math.max(1e-6, xs[i + 1] - xs[i]));
        m.push(d[0]);
        for (let i = 1; i < k - 1; i++)
            m.push(d[i - 1] * d[i] <= 0 ? 0 : (d[i - 1] + d[i]) / 2);
        m.push(d[k - 2]);
        for (let i = 0; i < k - 1; i++) {
            if (d[i] === 0) {
                m[i] = 0;
                m[i + 1] = 0;
                continue;
            }
            const a = m[i] / d[i], b = m[i + 1] / d[i], h = a * a + b * b;
            if (h > 9) {
                const t = 3 / Math.sqrt(h);
                m[i] = t * a * d[i];
                m[i + 1] = t * b * d[i];
            }
        }
        const out = [];
        for (let j = 0; j < n; j++) {
            const x = xs[0] + (xs[k - 1] - xs[0]) * j / (n - 1);
            let i = 0;
            while (i < k - 2 && x > xs[i + 1])
                i++;
            const hgt = xs[i + 1] - xs[i], t = Math.max(0, Math.min(1, (x - xs[i]) / Math.max(1e-6, hgt)));
            const t2 = t * t, t3 = t2 * t;
            const y = (2 * t3 - 3 * t2 + 1) * ys[i] + (t3 - 2 * t2 + t) * hgt * m[i] + (-2 * t3 + 3 * t2) * ys[i + 1] + (t3 - t2) * hgt * m[i + 1];
            out.push([x, y]);
        }
        return out;
    }

    function frosted(color) {
        return panel.blur.enabled ? Qt.alpha(color, panel.blur.opacity) : color;
    }

    // the glyph color on a solid fill: white on a dark or saturated one (blue, red), the island's black on a
    // light one (yellow, green, white), by the fill's luminance (colors.lightFill)
    function onColor(fill) {
        const l = 0.2126 * fill.r + 0.7152 * fill.g + 0.0722 * fill.b;
        return l > colors.lightFill ? island.color : colors.text;
    }

    // corner for `role` on something `size` tall: the style's value, never more than half the size
    // The notch's bottom corners (`attached`) follow its height like a MacBook's notch: small and square-ish
    // (corners.notch) up to a one-line pop-up's height, growing to corners.attached by corners.notchOpenAt,
    // so they round out smoothly as it springs open.
    function corner(role, size) {
        let r = corners[role];
        if (role === "attached") {
            const t = Math.max(0, Math.min(1, (size - restHeight) / Math.max(1, corners.notchOpenAt - restHeight)));
            r = corners.notch + (corners.attached - corners.notch) * t;
        }
        return Math.max(0, Math.min(r, size / 2));
    }
    // corner for something `size` tall sitting `inset` inside a shape whose corner is `outer`: concentric
    // with it, never below the style's `small` corner, never more than half the size
    function inner(outer, inset, size) {
        return Math.max(0, Math.min(Math.max(outer - inset, corners.small), size / 2));
    }

    // One continuous ("squircle") corner, Figma's corner smoothing: the arc is shortened and eased in by
    // two cubic curves, so the curvature ramps up instead of jumping like a plain arc. `budget` is the
    // longest the corner may run along each edge; smoothing gives way first when space is short (a pill
    // ends up with plain half circles).
    function cornerParams(r, s, budget) {
        r = Math.max(0, Math.min(r, budget));
        let p = (1 + s) * r;
        if (p > budget) {
            s = Math.max(0, budget / r - 1);
            p = budget;
        }
        const rad = Math.PI / 180;
        const arcMeasure = 90 * (1 - s);
        const arc = Math.sin(arcMeasure / 2 * rad) * r * Math.SQRT2;
        const alpha = (90 - arcMeasure) / 2;
        const p34 = r * Math.tan(alpha / 2 * rad);
        const beta = 45 * s;
        const c = p34 * Math.cos(beta * rad);
        const d = c * Math.tan(beta * rad);
        const b = (p - arc - c - d) / 3;
        return { r: r, p: p, a: 2 * b, b: b, c: c, d: d, arc: arc, sweep: arcMeasure * rad };
    }
    // SVG (relative commands) for a corner, drawn clockwise. k = quarter turns: 0 top-right, 1 bottom-right,
    // 2 bottom-left, 3 top-left.
    function cornerSvg(q, k) {
        if (q.r <= 0)
            return "";
        const pt = (x, y) => {
            for (let i = 0; i < k; i++)
                [x, y] = [-y, x];
            return x.toFixed(2) + " " + y.toFixed(2);
        };
        return " c " + pt(q.a, 0) + " " + pt(q.a + q.b, 0) + " " + pt(q.a + q.b + q.c, q.d)
            + " a " + q.r.toFixed(2) + " " + q.r.toFixed(2) + " 0 0 1 " + pt(q.arc, q.arc)
            + " c " + pt(q.d, q.c) + " " + pt(q.d, q.b + q.c) + " " + pt(q.d, q.a + q.b + q.c);
    }
    // SVG path of a w x h rectangle with smoothed corners of radius r (smoothing s, as island.cornerSmoothing):
    // the island's outline, the media covers
    // (x0, y0: where its top-left sits, 0 0 by default: the glass rim draws an inset copy inside it)
    function roundedRectPath(w, h, r, s, x0, y0) {
        if (w <= 0 || h <= 0)
            return "";
        const ox = x0 || 0, oy = y0 || 0;
        const q = cornerParams(r, s, Math.min(w, h) / 2);
        const n = v => v.toFixed(2);
        return "M " + n(ox + q.p) + " " + n(oy) + " H " + n(ox + w - q.p) + cornerSvg(q, 0) + " V " + n(oy + h - q.p) + cornerSvg(q, 1) + " H " + n(ox + q.p) + cornerSvg(q, 2) + " V " + n(oy + q.p) + cornerSvg(q, 3) + " Z";
    }
    // the length of roundedRectPath's outline (the drop zone fits its dashes to it, so the pattern closes
    // without a seam): the straight edges, the arcs, and each corner's two curves (measured in steps)
    function roundedRectLength(w, h, r, s) {
        if (w <= 0 || h <= 0)
            return 0;
        const q = cornerParams(r, s, Math.min(w, h) / 2);
        let curve = 0;
        if (q.r > 0) {
            const steps = 32;
            const x3 = q.a + q.b + q.c, y3 = q.d;
            let px = 0, py = 0;
            for (let i = 1; i <= steps; i++) {
                const t = i / steps, u = 1 - t;
                const x = 3 * u * u * t * q.a + 3 * u * t * t * (q.a + q.b) + t * t * t * x3;
                const y = t * t * t * y3;
                curve += Math.hypot(x - px, y - py);
                px = x;
                py = y;
            }
        }
        return 2 * (w - 2 * q.p) + 2 * (h - 2 * q.p) + 4 * (2 * curve + q.r * q.sweep);
    }

    // ---- internals ----

    // JSON with comments (// line, /* block */) and trailing commas -> plain JSON. String contents are
    // copied untouched; a comma is written only once the next real character isn't a closing bracket.
    function jsonc(text) {
        let out = "";
        let comma = false;
        let i = 0;
        const n = text.length;
        while (i < n) {
            const c = text[i];
            if (c === "/" && text[i + 1] === "/") {
                while (i < n && text[i] !== "\n")
                    i++;
            } else if (c === "/" && text[i + 1] === "*") {
                const end = text.indexOf("*/", i + 2);
                i = end < 0 ? n : end + 2;
            } else if (c === " " || c === "\t" || c === "\n" || c === "\r") {
                out += c;
                i++;
            } else if (c === ",") {
                if (comma)
                    out += ",";     // ",," stays invalid, as in JSON
                comma = true;
                i++;
            } else {
                if (comma && c !== "}" && c !== "]")
                    out += ",";
                comma = false;
                if (c === '"') {
                    let j = i + 1;
                    while (j < n && text[j] !== '"')
                        j += text[j] === "\\" ? 2 : 1;
                    out += text.slice(i, j + 1);
                    i = j + 1;
                } else {
                    out += c;
                    i++;
                }
            }
        }
        return out;
    }

    // nested object of schema defaults: "a.b.c": 1  ->  { a: { b: { c: 1 } } }
    function defaults(schema) {
        const out = {};
        for (const section of schema.sections || [])
            for (const group of section.groups || [])
                for (const s of group.settings || []) {
                    const parts = s.key.split(".");
                    let o = out;
                    for (let i = 0; i < parts.length - 1; i++)
                        o = o[parts[i]] = o[parts[i]] || {};
                    o[parts[parts.length - 1]] = s.default;
                }
        return out;
    }

    // user values win; objects merge key by key; arrays and scalars replace
    function merge(base, over) {
        if (over === undefined)
            return base;
        if (typeof base !== "object" || base === null || Array.isArray(base) || typeof over !== "object" || over === null || Array.isArray(over))
            return over;
        const out = Object.assign({}, base);
        for (const k in over)
            out[k] = merge(base[k], over[k]);
        return out;
    }

    // invalid config.jsonc: keep the previous values, or (at startup, when there are none) the schema
    // defaults, so a typo never takes the whole shell down. An unreadable schema.json (caught mid-write,
    // or empty for a moment) keeps the previous values too: building from no defaults left every
    // setting undefined and the whole island broken until the next good read (2026-11-19, 400+
    // warnings in a burst).
    function build(userText, schemaText) {
        let schema;
        try {
            schema = JSON.parse(schemaText);
        } catch (e) {
            if (root.data) {
                console.warn("Config: schema.json is not valid JSON, keeping the previous values:", e);
                return root.data;
            }
            schema = { "sections": [] };
        }
        const base = defaults(schema);
        let u;
        try {
            u = JSON.parse(jsonc(userText));
        } catch (e) {
            console.warn("Config: config.jsonc is not valid JSON, keeping the previous values:", e);
            return root.data || base;
        }
        return merge(base, u);
    }

    function reload() {
        const d = build(userFile.text(), schemaFile.text());
        if (d)
            root.data = d;
    }

    FileView {
        id: schemaFile
        path: Qt.resolvedUrl("../config/schema.json")
        blockLoading: true      // values must exist before the first frame
        watchChanges: true
        // reload() here is FileView's own (re-reads the file); onLoaded then rebuilds the values
        onFileChanged: reload()
        onLoaded: root.reload()
    }
    FileView {
        id: userFile
        path: Qt.resolvedUrl("../config/config.jsonc")
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.reload()
    }
}
