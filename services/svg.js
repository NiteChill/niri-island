.pragma library

// Reads an SVG file's text into what widgets/Icon draws (services/Svg.qml caches it per file). Pure JS,
// no QML: tools/test-svg.js runs it under node.
//
// It reads what icon sets actually ship (Material, Lucide, Tabler, Feather, Figma / Inkscape exports):
//  - <path>, <rect> (rx / ry), <circle>, <ellipse>, <line>, <polyline>, <polygon>
//  - fills and strokes, attributes or style="", inherited through <g> / <svg> (Lucide puts stroke="currentColor"
//    stroke-width="2" on the <svg>): fill / stroke "none" or "transparent" = not painted, any other paint
//    (a color, currentColor, a gradient) = painted in the icon's one color; stroke-width, -linecap,
//    -linejoin; fill-rule / clip-rule evenodd; display="none", visibility="hidden", (fill-/stroke-)opacity 0
//  - transforms (matrix, translate, scale, rotate, skewX, skewY) on any element or group: baked into the
//    path (arcs become curves under a transform that isn't a plain scale + move)
//  - no viewBox: width / height
// Not drawn, reported in `unsupported` (tools/check-config.py fails on them): <use>, <image>, <text>,
// <foreignObject>, clip-path / mask, dashes. <defs>, <clipPath>, <mask>, <style>, <title>... are skipped.
//
// Result: { x, y, w, h (the viewBox), layers: [{ path, fill (bool), evenOdd, stroke (width in viewBox units,
// 0 = none), cap, join }] (one per paint style: the icon has one color, so everything with the same style
// is one path), path (every shape's outline, joined: a handwriting's line), parts: [{ x, y, w, h }]
// (the bounds of each subpath through its end points, control points left out: Battery finds its body,
// MediaMode the skip triangle's), unsupported: [names] } or null when there's nothing to draw.

const SKIP = ["defs", "clipPath", "mask", "symbol", "pattern", "marker", "linearGradient", "radialGradient", "style", "title", "desc", "metadata", "filter", "script"];
const UNSUPPORTED = ["use", "image", "text", "foreignObject"];
const ARITY = { "m": 2, "l": 2, "h": 1, "v": 1, "c": 6, "s": 4, "q": 4, "t": 2, "a": 7, "z": 0 };
const NUM = /^[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?/;
const IDENTITY = [1, 0, 0, 1, 0, 0];

function parse(text) {
    text = String(text || "").replace(/<!--[\s\S]*?-->/g, "").replace(/<!\[CDATA\[[\s\S]*?\]\]>/g, "").replace(/<[?!][^>]*>/g, "");
    const tagRe = /<(\/?)([\w:.-]+)((?:\s+[\w:.-]+\s*=\s*(?:"[^"]*"|'[^']*'))*)\s*(\/?)>/g;
    const root = { "fill": true, "stroke": false, "strokeWidth": 1, "cap": "butt", "join": "miter", "evenOdd": false, "m": IDENTITY };
    const stack = [];
    let ctx = root, box = null, skipDepth = 0, t;
    const layers = {}, order = [], all = [], unsupported = [];
    const note = what => {
        if (unsupported.indexOf(what) < 0)
            unsupported.push(what);
    };
    while ((t = tagRe.exec(text))) {
        const closing = t[1] === "/", name = t[2].replace(/^svg:/, ""), selfClosing = t[4] === "/";
        if (closing) {
            if (skipDepth > 0)
                skipDepth--;
            else if (stack.length)
                ctx = stack.pop();
            continue;
        }
        if (skipDepth > 0) {
            if (!selfClosing)
                skipDepth++;
            continue;
        }
        if (SKIP.indexOf(name) >= 0) {
            if (!selfClosing)
                skipDepth = 1;
            continue;
        }
        const a = attributes(t[3]);
        if (name === "svg" && !box)
            box = viewBox(a);
        if (UNSUPPORTED.indexOf(name) >= 0)
            note("<" + name + ">");
        if (a["clip-path"] && a["clip-path"] !== "none")
            note("clip-path");
        if (a["mask"] && a["mask"] !== "none")
            note("mask");
        if (a["stroke-dasharray"] && a["stroke-dasharray"] !== "none")
            note("stroke-dasharray");
        const own = inherit(ctx, a);
        const d = own.hidden ? "" : shapeData(name, a);
        if (d) {
            const out = normalize(d, own.m);
            if (out.path) {
                all.push(out);
                if (own.fill)
                    addLayer(layers, order, { "fill": true, "evenOdd": own.evenOdd, "stroke": 0, "cap": "", "join": "" }, out.path);
                if (own.stroke && own.strokeWidth > 0)
                    addLayer(layers, order, { "fill": false, "evenOdd": false, "stroke": own.strokeWidth * scaleOf(own.m), "cap": own.cap, "join": own.join }, out.path);
            }
        }
        if (!selfClosing) {
            stack.push(ctx);
            ctx = own;
        }
    }
    if (!box || !(box[2] > 0 && box[3] > 0) || !all.length)
        return null;
    return {
        "x": box[0], "y": box[1], "w": box[2], "h": box[3],
        "layers": order.map(k => layers[k]),
        "path": all.map(o => o.path).join(" "),
        "parts": [].concat.apply([], all.map(o => o.parts)),
        "unsupported": unsupported
    };
}

function addLayer(layers, order, style, path) {
    const key = [style.fill, style.evenOdd, style.stroke, style.cap, style.join].join("|");
    if (!(key in layers)) {
        style.path = path;
        layers[key] = style;
        order.push(key);
    } else
        layers[key].path += " " + path;
}

function attributes(s) {
    const a = {};
    const re = /([\w:.-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')/g;
    let m;
    while ((m = re.exec(s)))
        a[m[1]] = m[2] !== undefined ? m[2] : m[3];
    // style="fill:none; stroke-width:2" wins over the attributes, as in CSS
    for (const decl of String(a.style || "").split(";")) {
        const i = decl.indexOf(":");
        if (i > 0)
            a[decl.slice(0, i).trim()] = decl.slice(i + 1).trim();
    }
    return a;
}

function viewBox(a) {
    const v = String(a.viewBox || "").trim().split(/[\s,]+/).map(Number);
    if (v.length === 4 && v.every(n => !isNaN(n)))
        return v;
    const w = parseFloat(a.width), h = parseFloat(a.height);
    return w > 0 && h > 0 ? [0, 0, w, h] : null;
}

function painted(v) {
    return !(v === "none" || v === "transparent");
}

// this element's paint and transform: its parent's, then its own attributes
function inherit(p, a) {
    const c = Object.assign({}, p);
    if (a.fill !== undefined)
        c.fill = painted(a.fill);
    if (a.stroke !== undefined)
        c.stroke = painted(a.stroke);
    if (a["fill-opacity"] !== undefined && parseFloat(a["fill-opacity"]) === 0)
        c.fill = false;
    if (a["stroke-opacity"] !== undefined && parseFloat(a["stroke-opacity"]) === 0)
        c.stroke = false;
    if (a["stroke-width"] !== undefined)
        c.strokeWidth = parseFloat(a["stroke-width"]) || 0;
    if (a["stroke-linecap"] !== undefined)
        c.cap = a["stroke-linecap"];
    if (a["stroke-linejoin"] !== undefined)
        c.join = a["stroke-linejoin"];
    const rule = a["fill-rule"] !== undefined ? a["fill-rule"] : a["clip-rule"];
    if (rule !== undefined)
        c.evenOdd = rule === "evenodd";
    if (a.display === "none" || a.visibility === "hidden" || (a.opacity !== undefined && parseFloat(a.opacity) === 0))
        c.hidden = true;
    if (a.transform)
        c.m = multiply(p.m, transform(a.transform));
    return c;
}

// ---- shapes -> path data ----
function shapeData(name, a) {
    const n = k => parseFloat(a[k]) || 0;
    if (name === "path")
        return a.d || "";
    if (name === "rect") {
        const x = n("x"), y = n("y"), w = n("width"), h = n("height");
        if (w <= 0 || h <= 0)
            return "";
        let rx = a.rx !== undefined ? n("rx") : n("ry"), ry = a.ry !== undefined ? n("ry") : rx;
        rx = Math.min(rx, w / 2);
        ry = Math.min(ry, h / 2);
        if (rx <= 0 || ry <= 0)
            return `M${x} ${y}H${x + w}V${y + h}H${x}Z`;
        const arc = (ex, ey) => `A${rx} ${ry} 0 0 1 ${ex} ${ey}`;
        return `M${x + rx} ${y}H${x + w - rx}${arc(x + w, y + ry)}V${y + h - ry}${arc(x + w - rx, y + h)}H${x + rx}${arc(x, y + h - ry)}V${y + ry}${arc(x + rx, y)}Z`;
    }
    if (name === "circle" || name === "ellipse") {
        const cx = n("cx"), cy = n("cy");
        const rx = name === "circle" ? n("r") : n("rx"), ry = name === "circle" ? n("r") : n("ry");
        if (rx <= 0 || ry <= 0)
            return "";
        return `M${cx - rx} ${cy}A${rx} ${ry} 0 1 0 ${cx + rx} ${cy}A${rx} ${ry} 0 1 0 ${cx - rx} ${cy}Z`;
    }
    if (name === "line")
        return `M${n("x1")} ${n("y1")}L${n("x2")} ${n("y2")}`;
    if (name === "polyline" || name === "polygon") {
        const p = (String(a.points || "").match(/[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?/g) || []).map(Number);
        if (p.length < 4)
            return "";
        let d = `M${p[0]} ${p[1]}`;
        for (let i = 2; i + 1 < p.length; i += 2)
            d += `L${p[i]} ${p[i + 1]}`;
        return name === "polygon" ? d + "Z" : d;
    }
    return "";
}

// ---- transforms: [a, b, c, d, e, f] = x' = a x + c y + e, y' = b x + d y + f ----
function multiply(m, n) {
    return [m[0] * n[0] + m[2] * n[1], m[1] * n[0] + m[3] * n[1], m[0] * n[2] + m[2] * n[3], m[1] * n[2] + m[3] * n[3], m[0] * n[4] + m[2] * n[5] + m[4], m[1] * n[4] + m[3] * n[5] + m[5]];
}
function transform(s) {
    let m = IDENTITY;
    const re = /(matrix|translate|scale|rotate|skewX|skewY)\s*\(([^)]*)\)/g;
    let t;
    while ((t = re.exec(s))) {
        const v = (t[2].match(/[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?/g) || []).map(Number);
        const rad = x => x * Math.PI / 180;
        let n = IDENTITY;
        if (t[1] === "matrix" && v.length === 6)
            n = v;
        else if (t[1] === "translate")
            n = [1, 0, 0, 1, v[0] || 0, v[1] || 0];
        else if (t[1] === "scale")
            n = [v[0], 0, 0, v.length > 1 ? v[1] : v[0], 0, 0];
        else if (t[1] === "rotate") {
            const c = Math.cos(rad(v[0] || 0)), sn = Math.sin(rad(v[0] || 0));
            n = [c, sn, -sn, c, 0, 0];
            if (v.length >= 3)
                n = multiply(multiply([1, 0, 0, 1, v[1], v[2]], n), [1, 0, 0, 1, -v[1], -v[2]]);
        } else if (t[1] === "skewX")
            n = [1, 0, Math.tan(rad(v[0] || 0)), 1, 0, 0];
        else if (t[1] === "skewY")
            n = [1, Math.tan(rad(v[0] || 0)), 0, 1, 0, 0];
        m = multiply(m, n);
    }
    return m;
}
function isIdentity(m) {
    return m[0] === 1 && m[1] === 0 && m[2] === 0 && m[3] === 1 && m[4] === 0 && m[5] === 0;
}
// a stroke's width under the transform (its average scale)
function scaleOf(m) {
    return Math.sqrt(Math.abs(m[0] * m[3] - m[1] * m[2]));
}

// ---- path data -> absolute commands, transformed ----
// Tokens per command, arc flags read as one digit each ("a5 5 0 01 10 10" is valid SVG).
function tokenize(d) {
    const out = [];
    let i = 0, cmd = "", argc = 0;
    while (i < d.length) {
        const ch = d[i];
        if (/[\s,]/.test(ch)) {
            i++;
            continue;
        }
        if (/[a-zA-Z]/.test(ch)) {
            if (!(ch.toLowerCase() in ARITY))
                break;
            cmd = ch;
            argc = 0;
            out.push(ch);
            i++;
            continue;
        }
        const k = argc % 7;
        if (cmd.toLowerCase() === "a" && (k === 3 || k === 4) && (ch === "0" || ch === "1")) {
            out.push(Number(ch));
            i++;
        } else {
            const m = NUM.exec(d.slice(i));
            if (!m)
                break;
            out.push(Number(m[0]));
            i += m[0].length;
        }
        argc++;
    }
    return out;
}

// { path: absolute path data (transformed), parts: end point bounds of each subpath }
function normalize(d, m) {
    const tok = tokenize(d);
    const plain = isIdentity(m);
    // a plain scale + move keeps arcs (radii scaled); anything else turns them into curves
    const axisAligned = m[1] === 0 && m[2] === 0;
    const P = (x, y) => [m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]];
    const f = v => String(Math.round(v * 1000) / 1000);
    const out = [], parts = [];
    let box = null;
    const add = (x, y) => {
        const [px, py] = P(x, y);
        if (!box) {
            box = [px, py, px, py];
            parts.push(box);
        }
        box[0] = Math.min(box[0], px);
        box[1] = Math.min(box[1], py);
        box[2] = Math.max(box[2], px);
        box[3] = Math.max(box[3], py);
    };
    const emit = (c, pts) => {
        let s = c;
        for (let i = 0; i < pts.length; i += 2) {
            const [px, py] = P(pts[i], pts[i + 1]);
            s += (i ? " " : "") + f(px) + " " + f(py);
        }
        out.push(s);
    };
    let i = 0, cmd = "", x = 0, y = 0, sx = 0, sy = 0, lastC = null, lastQ = null;
    while (i < tok.length) {
        if (typeof tok[i] === "string")
            cmd = tok[i++];
        const c = cmd.toLowerCase(), rel = cmd !== cmd.toUpperCase();
        if (c === "z") {
            out.push("Z");
            x = sx;
            y = sy;
            lastC = lastQ = null;
            box = null; // a moveto-less subpath after Z starts at the same point: counts as a new part
            cmd = "";
            if (i < tok.length && typeof tok[i] !== "string")
                break;
            continue;
        }
        const n = tok.slice(i, i + ARITY[c]);
        if (!(c in ARITY) || n.length < ARITY[c] || n.some(v => typeof v !== "number"))
            break;
        i += ARITY[c];
        const ox = rel ? x : 0, oy = rel ? y : 0;
        let prevC = lastC, prevQ = lastQ;
        lastC = lastQ = null;
        if (c === "m") {
            x = ox + n[0];
            y = oy + n[1];
            sx = x;
            sy = y;
            box = null;
            emit("M", [x, y]);
            add(x, y);
            cmd = rel ? "l" : "L"; // pairs after a moveto are linetos
            continue;
        }
        if (!box)
            add(x, y); // drawing after a Z without a moveto: the subpath starts where the last one closed
        if (c === "l" || c === "h" || c === "v") {
            x = c === "v" ? x : ox + n[0];
            y = c === "h" ? y : (c === "v" ? oy + n[0] : oy + n[1]);
            emit("L", [x, y]);
        } else if (c === "c" || c === "s") {
            const c1 = c === "c" ? [ox + n[0], oy + n[1]] : prevC ? [2 * x - prevC[0], 2 * y - prevC[1]] : [x, y];
            const r = c === "c" ? n.slice(2) : n;
            const c2 = [ox + r[0], oy + r[1]];
            x = ox + r[2];
            y = oy + r[3];
            emit("C", [c1[0], c1[1], c2[0], c2[1], x, y]);
            lastC = c2;
        } else if (c === "q" || c === "t") {
            const c1 = c === "q" ? [ox + n[0], oy + n[1]] : prevQ ? [2 * x - prevQ[0], 2 * y - prevQ[1]] : [x, y];
            x = ox + (c === "q" ? n[2] : n[0]);
            y = oy + (c === "q" ? n[3] : n[1]);
            emit("Q", [c1[0], c1[1], x, y]);
            lastQ = c1;
        } else if (c === "a") {
            const ex = ox + n[5], ey = oy + n[6];
            if (plain || axisAligned) {
                const [px, py] = P(ex, ey);
                // flipping one axis mirrors the arc: its sweep turns the other way
                const sweep = m[0] * m[3] < 0 ? 1 - n[4] : n[4];
                out.push("A" + [f(Math.abs(n[0] * m[0])), f(Math.abs(n[1] * m[3])), f(n[2]), n[3], sweep, f(px), f(py)].join(" "));
            } else
                for (const seg of arcToCurves(x, y, n[0], n[1], n[2], n[3], n[4], ex, ey))
                    emit("C", seg);
            x = ex;
            y = ey;
        }
        add(x, y);
    }
    return {
        "path": out.join(""),
        "parts": parts.map(b => ({ "x": b[0], "y": b[1], "w": b[2] - b[0], "h": b[3] - b[1] }))
    };
}

// an elliptical arc (SVG's endpoint form) as cubic curves, each at most a quarter turn: [[c1x, c1y, c2x,
// c2y, x, y], ...] (the SVG spec's appendix B.2.4 conversion)
function arcToCurves(x1, y1, rx, ry, angle, large, sweep, x2, y2) {
    if (rx === 0 || ry === 0 || (x1 === x2 && y1 === y2))
        return [[x1, y1, x2, y2, x2, y2]];
    rx = Math.abs(rx);
    ry = Math.abs(ry);
    const phi = angle * Math.PI / 180, cp = Math.cos(phi), sp = Math.sin(phi);
    const dx = (x1 - x2) / 2, dy = (y1 - y2) / 2;
    const xp = cp * dx + sp * dy, yp = -sp * dx + cp * dy;
    const lambda = xp * xp / (rx * rx) + yp * yp / (ry * ry);
    if (lambda > 1) {
        rx *= Math.sqrt(lambda);
        ry *= Math.sqrt(lambda);
    }
    const num = rx * rx * ry * ry - rx * rx * yp * yp - ry * ry * xp * xp;
    const den = rx * rx * yp * yp + ry * ry * xp * xp;
    const co = (large === sweep ? -1 : 1) * Math.sqrt(Math.max(0, num / den));
    const cxp = co * rx * yp / ry, cyp = -co * ry * xp / rx;
    const cx = cp * cxp - sp * cyp + (x1 + x2) / 2, cy = sp * cxp + cp * cyp + (y1 + y2) / 2;
    const ang = (ux, uy, vx, vy) => {
        const a = Math.atan2(ux * vy - uy * vx, ux * vx + uy * vy);
        return a;
    };
    const t1 = ang(1, 0, (xp - cxp) / rx, (yp - cyp) / ry);
    let dt = ang((xp - cxp) / rx, (yp - cyp) / ry, (-xp - cxp) / rx, (-yp - cyp) / ry);
    if (!sweep && dt > 0)
        dt -= 2 * Math.PI;
    else if (sweep && dt < 0)
        dt += 2 * Math.PI;
    const segs = Math.ceil(Math.abs(dt) / (Math.PI / 2) - 1e-9);
    const step = dt / segs, k = 4 / 3 * Math.tan(step / 4);
    const pt = t => [cx + rx * Math.cos(t) * cp - ry * Math.sin(t) * sp, cy + rx * Math.cos(t) * sp + ry * Math.sin(t) * cp];
    const dpt = t => [-rx * Math.sin(t) * cp - ry * Math.cos(t) * sp, -rx * Math.sin(t) * sp + ry * Math.cos(t) * cp];
    const out = [];
    for (let s = 0; s < segs; s++) {
        const a = t1 + s * step, b = a + step;
        const p0 = pt(a), p1 = pt(b), d0 = dpt(a), d1 = dpt(b);
        out.push([p0[0] + k * d0[0], p0[1] + k * d0[1], p1[0] - k * d1[0], p1[1] - k * d1[1], p1[0], p1[1]]);
    }
    return out;
}
