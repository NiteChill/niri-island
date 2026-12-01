import QtQuick

import "../../services"
import "../../services/system" as Sys

// The launcher's search itself, nothing drawn (SearchMode holds one: `search`): from what's typed (query)
// and the chosen kind (scope, "" = everything), the results in order. Kinds with a mode each
// (search.<kind>.mode: always / prefix / off) and prefixes (prefixOf); the calculator (calc), the web
// search (web), files and the Settings app's settings by name, the island's panels and the apps scored
// against the query (score). Moved out of SearchMode on 2026-12-02.
QtObject {
    id: search

    property string query: ""
    property string scope: ""
    // the notch (its modeList + extraModes: the panels the launcher lists)
    property var island: null
    readonly property var layout: Config.search

    // the kinds with a mode and prefixes; scope "" = everything, else only that kind (shown as a pill)
    readonly property var kinds: ["calc", "files", "settings", "web"]

    function kindMode(k) {
        return Config.search[k].mode;
    }

    // shown with nothing chosen: the kinds in "always" mode
    function mixed(k) {
        return scope === "" && kindMode(k) === "always";
    }

    // the longest prefix of a kind that isn't off the text starts with, e.g. "files:" before "f:":
    // { kind, prefix }, or null
    function prefixOf(text) {
        const t = text.toLowerCase();
        let best = null;
        for (const k of kinds) {
            if (kindMode(k) === "off")
                continue;
            for (const p of Config.search[k].prefixes)
                if ((!best || p.length > best.prefix.length) && t.startsWith(p.toLowerCase()))
                    best = { "kind": k, "prefix": p };
        }
        return best;
    }

    // a calculation if the query is only numbers/operators, e.g. "12*(3+4)" or "2^10"
    readonly property var calc: {
        if (scope !== "calc" && !mixed("calc"))
            return null;
        const q = query.trim();
        if (!/^[\d\s+\-*/().%^,]+$/.test(q) || !/\d/.test(q) || !/[+\-*/%^]/.test(q))
            return null;
        try {
            // safe: the charset above can only express arithmetic
            const v = Function('"use strict"; return (' + q.replace(/\^/g, "**").replace(/,/g, ".") + ")")();
            if (typeof v !== "number" || !isFinite(v))
                return null;
            return {
                "calc": true,
                "kind": "calc",
                "name": String(Math.round(v * 1e10) / 1e10),
                "subtitle": ""
            };
        } catch (e) {
            return null;
        }
    }

    // the web: searching for what's typed, or opening it if it's an address ("rust-lang.org"); always the
    // last result, so it's the one Enter picks when nothing else matches
    readonly property var web: {
        const cfg = layout.web;
        const q = query.trim();
        if (q.length === 0 || (scope !== "web" && !mixed("web")))
            return null;
        const address = cfg.openAddresses && /^(https?:\/\/)?[^\s\/.]+(\.[^\s\/.]+)*\.[a-z]{2,}(:\d+)?(\/\S*)?$/i.test(q);
        return {
            "kind": address ? "link" : "web",
            "url": address ? (/^https?:\/\//i.test(q) ? q : "https://" + q) : cfg.url.replace("{query}", encodeURIComponent(q)),
            "name": q,
            "subtitle": address ? "" : cfg.engine,
            "icon": cfg.icon
        };
    }

    function score(app, q) {
        const name = (app.name || "").toLowerCase();
        if (name.startsWith(q))
            return 4;
        if (name.split(/[\s\-_]/).some(w => w.startsWith(q)))
            return 3;
        if (name.includes(q))
            return 2;
        const extra = ((app.genericName || "") + " " + (app.keywords || []).join(" ") + " " + (app.comment || "")).toLowerCase();
        return extra.includes(q) ? 1 : 0;
    }

    // file search: name starts with the query > a word in the name does > name contains it > path does;
    // then folders first, shallower first, then by name
    function fileResults(q) {
        const cfg = Config.search.files;
        const scored = [];
        for (const f of Sys.Launcher.files) {
            const name = f.name.toLowerCase();
            let s = 0;
            if (name.startsWith(q))
                s = 4;
            else if (name.split(/[\s\-_.]/).some(w => w.startsWith(q)))
                s = 3;
            else if (name.includes(q))
                s = 2;
            else if (Sys.Desktop.prettyPath(f.path).toLowerCase().includes(q))
                s = 1;
            if (s > 0)
                scored.push({ "s": s, "f": f });
        }
        scored.sort((a, b) => b.s - a.s || b.f.dir - a.f.dir || a.f.depth - b.f.depth || a.f.name.localeCompare(b.f.name));
        return scored.slice(0, layout.maxResults).map(r => ({
                    "s": r.s,
                    "file": r.f,
                    "kind": r.f.dir ? "folder" : "file",
                    "name": r.f.name,
                    "subtitle": Sys.Desktop.prettyPath(r.f.parent),
                    "icon": r.f.dir ? cfg.folderIcon : cfg.imageExtensions.includes(r.f.ext) ? cfg.imageIcon : cfg.fileIcon
                }));
    }

    // settings: by their name, then by their page's; a page itself is listed as a setting too
    function settingResults(q) {
        const scored = [];
        for (const e of Sys.Launcher.settingsIndex) {
            const s = score({ "name": e.title, "genericName": e.pageLabel, "keywords": [], "comment": "" }, q);
            if (s > 0)
                scored.push({ "s": s, "e": e });
        }
        scored.sort((a, b) => b.s - a.s || a.e.title.localeCompare(b.e.title));
        return scored.slice(0, layout.maxResults).map(r => ({
                    "s": r.s,
                    "setting": r.e,
                    "kind": "setting",
                    "name": r.e.title,
                    "subtitle": r.e.title === r.e.pageLabel ? "" : r.e.pageLabel,
                    // the page's own icon from the Settings app (its index gives the file), else the gear
                    "icon": Config.search.settings.pageIcons && r.e.iconFile ? r.e.iconFile : Config.search.settings.icon,
                    "flip": Config.search.settings.pageIcons && !!r.e.flip
                }));
    }

    readonly property var results: {
        const q = query.trim().toLowerCase();
        if (q.length === 0)
            return [];
        if (scope === "files")
            return fileResults(q);
        if (scope === "settings")
            return settingResults(q);
        if (scope === "calc")
            return calc ? [calc] : [];
        if (scope === "web")
            return web ? [web] : [];
        let out = [];
        const apps = Sys.Launcher.apps;
        const scored = [];
        // island panels first on equal score (+0.5)
        const modes = island ? island.modeList.concat(island.extraModes) : [];
        for (let i = 0; i < modes.length; i++) {
            const l = modes[i].launcher;
            if (!l || modes[i] === mode)
                continue;
            const s = score({ "name": l.title, "genericName": l.subtitle, "keywords": (l.keywords || "").split(/\s+/), "comment": "" }, q);
            if (s > 0)
                scored.push({ "s": s + 0.5, "panel": modes[i] });
        }
        for (let i = 0; i < apps.length; i++) {
            const s = score(apps[i], q);
            if (s > 0)
                scored.push({ "s": s, "app": apps[i] });
        }
        // actions from config (+0.25 on equal score: after panels, before apps)
        const actions = layout.actions || [];
        for (let i = 0; i < actions.length; i++) {
            const a = actions[i];
            const s = score({ "name": a.title, "genericName": a.subtitle, "keywords": (a.keywords || "").split(/\s+/), "comment": "" }, q);
            if (s > 0)
                scored.push({ "s": s + 0.25, "action": a });
        }
        // files and settings shown always: their best few, just after apps on an equal score
        if (mixed("files"))
            // by their name only: a match deep in a path is too vague among everything else
            for (const r of fileResults(q).filter(r => r.s >= 2).slice(0, Config.search.files.mixedResults))
                scored.push({ "s": r.s - 0.1, "item": r });
        if (mixed("settings"))
            for (const r of settingResults(q).slice(0, Config.search.settings.mixedResults))
                scored.push({ "s": r.s - 0.05, "item": r });
        const label = r => r.item ? r.item.name : r.panel ? r.panel.launcher.title : r.action ? r.action.title : r.app.name;
        scored.sort((a, b) => b.s - a.s || label(a).localeCompare(label(b)));
        for (let i = 0; i < scored.length && out.length < layout.maxResults - (calc ? 1 : 0) - (web ? 1 : 0); i++) {
            const r = scored[i];
            if (r.item) {
                out.push(r.item);
                continue;
            }
            out.push(r.panel ? {
                "s": r.s,
                "kind": "panel",
                "panel": r.panel,
                "name": r.panel.launcher.title,
                "subtitle": r.panel.launcher.subtitle || "",
                "icon": r.panel.launcher.icon
            } : r.action ? {
                "s": r.s,
                "kind": "action",
                "action": r.action,
                "name": r.action.title,
                "subtitle": r.action.subtitle || "",
                "icon": r.action.icon
            } : {
                "s": r.s,
                "kind": "app",
                "app": r.app,
                "name": r.app.name,
                "subtitle": r.app.genericName || r.app.comment || ""
            });
        }
        // group by kind, groups in order of their best match (out is sorted, so first seen = best);
        // a calculation always comes first
        const group = r => r.kind === "folder" ? "file" : r.kind;
        const order = [];
        for (const r of out) {
            if (!order.includes(group(r)))
                order.push(group(r));
        }
        const grouped = calc ? [calc] : [];
        for (const k of order)
            for (const r of out)
                if (group(r) === k)
                    grouped.push(r);
        if (web)
            grouped.push(web);
        return grouped;
    }
}
