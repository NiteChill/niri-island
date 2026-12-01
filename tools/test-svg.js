// Checks services/svg.js (what widgets/Icon draws) against a real SVG renderer: each file is rendered as
// it is and as Icon would draw it (the layers svg.js returns, rebuilt as plain paths), both by librsvg
// through ImageMagick, and the two pictures compared. Run: node tools/test-svg.js [files...]
// (default: every SVG in assets/ and tools/svg-fixtures/). Needs `magick` with SVG support.
const fs = require("fs"), path = require("path"), os = require("os"), { execFileSync } = require("child_process");

const root = path.join(__dirname, "..");
const lib = fs.readFileSync(path.join(root, "services/svg.js"), "utf8").replace(/^\.pragma library/m, "");
const svg = new Function(lib + "; return { parse };")();

function walk(dir) {
    return fs.readdirSync(dir, { withFileTypes: true }).flatMap(e => e.isDirectory() ? walk(path.join(dir, e.name)) : e.name.endsWith(".svg") ? [path.join(dir, e.name)] : []);
}
const files = process.argv.length > 2 ? process.argv.slice(2) : [...walk(path.join(root, "assets")), ...walk(path.join(__dirname, "svg-fixtures"))];

// Icon's drawing as an SVG: every layer in black, strokes at their width
function rebuild(g) {
    const layers = g.layers.map(l => l.fill
        ? `<path d="${l.path}" fill="#000"${l.evenOdd ? ' fill-rule="evenodd"' : ""}/>`
        : `<path d="${l.path}" fill="none" stroke="#000" stroke-width="${l.stroke}" stroke-linecap="${l.cap}" stroke-linejoin="${l.join}"/>`);
    return `<svg xmlns="http://www.w3.org/2000/svg" width="${g.w}" height="${g.h}" viewBox="${g.x} ${g.y} ${g.w} ${g.h}">${layers.join("")}</svg>`;
}
// the original, flattened to black on transparent (colors don't matter: Icon has one)
function render(file, out, g) {
    const size = 96;
    execFileSync("magick", ["-background", "none", "-density", String(Math.max(1, 72 * size / Math.max(g.w, g.h))), file, "-alpha", "extract", "-resize", `${size}x${size}!`, out]);
}

const tmp = fs.mkdtempSync(path.join(os.tmpdir(), "svgtest-"));
let bad = 0;
for (const file of files) {
    const name = path.relative(root, file);
    const g = svg.parse(fs.readFileSync(file, "utf8"));
    if (!g) {
        console.log(`FAIL ${name}: nothing parsed`);
        bad++;
        continue;
    }
    const rebuilt = path.join(tmp, "rebuilt.svg");
    fs.writeFileSync(rebuilt, rebuild(g));
    // the original at the same intrinsic size as the rebuilt one (its width / height swapped for the viewBox's)
    const original = path.join(tmp, "original.svg");
    fs.writeFileSync(original, fs.readFileSync(file, "utf8").replace(/<svg\b[^>]*>/, tag =>
        tag.replace(/\s(width|height)="[^"]*"/g, "").replace(/^<svg/, `<svg width="${g.w}" height="${g.h}"`)));
    render(original, path.join(tmp, "a.png"), g);
    render(rebuilt, path.join(tmp, "b.png"), g);
    // pixels differing by more than a quarter (antialiasing aside)
    let diff;
    try {
        diff = execFileSync("magick", ["compare", "-metric", "AE", "-fuzz", "25%", path.join(tmp, "a.png"), path.join(tmp, "b.png"), "null:"], { "stdio": ["ignore", "pipe", "pipe"] }).toString();
    } catch (e) {
        diff = (e.stderr || "").toString();
    }
    const n = parseFloat(diff) || 0;
    const note = g.unsupported.length ? ` (unsupported: ${g.unsupported.join(", ")})` : "";
    if (n > 4) {
        console.log(`FAIL ${name}: ${n} pixels differ${note}`);
        bad++;
    } else if (note)
        console.log(`note ${name}${note}`);
}
fs.rmSync(tmp, { "recursive": true });
console.log(bad ? `${bad} of ${files.length} differ` : `OK: ${files.length} SVGs drawn as their files say`);
process.exit(bad ? 1 : 0);
