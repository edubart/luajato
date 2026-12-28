#!/usr/bin/env python3
"""update-numbers.py DATA_DIR: puts a measurement into the site.

DATA_DIR has short-cases.tsv and short-summary.json, and maybe long-summary.json.
Writes site/data.js and site/results.tsv, and the text of every <span data-n="GROUP.ENGINE[.FIELD]"> in the pages.
Cases of the evaluation split have no names here, and must not get any."""
import csv, json, math, pathlib, re, subprocess, sys

src, site = pathlib.Path(sys.argv[1]), pathlib.Path(__file__).parent / "site"
summary = {k: json.load(open(src / f"{k}-summary.json"))["groups"] for k in ("short", "long") if (src / f"{k}-summary.json").exists()}
rows = list(csv.DictReader(open(src / "short-cases.tsv"), delimiter="\t"))

git = lambda *a: subprocess.run(["git", *a], cwd=pathlib.Path(__file__).parent, check=True, capture_output=True, text=True).stdout
def sources(rev="origin/jit", top="bench/cases/"):
    """Where the source of each case is, by the rules of bench/catalog.lua: "file.lua", or "file.lua#L12" in a file of several."""
    where = {}
    for m in re.finditer(r"^\S+?:(\S+?):(\d+):(.*)$", git("grep", "-n", "-E", r"^(-- (train|holdout|evaluation)|function M\.[a-z0-9_]+\(\s*\))", rev, "--", top), re.M):
        path, line, code = m[1][len(top):], int(m[2]), m[3]
        area, _, stem = path.rpartition("/")
        if area.count("/") != 1: continue
        if line == 1: single = re.search(r"\b(program|loop|awfy|sunspider)\b", code)
        if single: where[f"{area}/{stem[:-4]}"] = path
        elif line > 1 and code.startswith("function"): where[f"{area}/{code[11:code.index('(')]}"] = f"{path}#L{line}"
    return where
where = sources()

num = lambda s: float(s) if s not in ("", "-", None) else None
cases = []
for r in rows:
    unread = r["split"] == "evaluation"
    if unread != r["case"].startswith("evaluation "): sys.exit("evaluation case with a name: " + r["case"])
    cases.append(["" if unread else r["case"], r["split"][0]] + [num(r[f"{e}_{f}"]) for e in ("luajit", "stock") for f in ("ratio", "low95", "high95")] + ([] if unread else [where[r["case"]]]))
groups = {g: {e: [v[e][f] for f in ("speed", "low95", "high95", "cases", "slower")] for e in v if v[e]} for g, v in summary["short"].items()}
(site / "data.js").write_text("// written by update-numbers.py\nconst GROUPS = " + json.dumps(groups) + ";\n"
    "// name (none for an unread case), split, time of LuaJIT / LuaJato, low, high, the same for stock Lua, source file\n"
    "const CASES = [\n" + ",\n".join(json.dumps(c) for c in cases) + "\n];\n")
(site / "results.tsv").write_text((src / "short-cases.tsv").read_text())

def text(key, digits):
    kind = "short"
    if key.startswith("long."): kind, key = "long", key[5:]
    group, engine, field = (key.split(".") + ["speed"])[:3]
    v = summary[kind][group][engine][field]
    return f"{v:.{digits}f}" if isinstance(v, float) else str(v)
def bars():
    """LuaJIT and LuaJato against stock Lua, as means over the cases that all three can run."""
    log, out = math.log, []
    def add(name, group, only):
        g = summary["short"][group]
        # the cases that LuaJIT cannot run are taken out of the mean against stock Lua
        out55 = [c[5] for c in cases if only(c) and c[2] is None]
        n = g["stock"]["cases"] - len(out55)
        if n != g["luajit"]["cases"]: sys.exit(f"{group}: {n} cases, but {g['luajit']['cases']} with LuaJIT")
        ours = math.exp((log(g["stock"]["speed"]) * g["stock"]["cases"] - sum(map(log, out55))) / n)
        out.append((name, n, ours / g["luajit"]["speed"], ours))
    names = {"stdlib": "standard library", "runtime": "calls, objects, closures"}
    for k, g in summary["short"].items():
        if k not in ("all", "train", "holdout", "evaluation") and g["luajit"] and g["luajit"]["cases"] >= 5:
            add(names.get(k, k), k, lambda c: c[0].startswith(k + "/"))
    out.sort(key=lambda r: -r[3])
    kinds, out = out, []
    add("All", "all", lambda c: True)
    add("Unseen", "evaluation", lambda c: c[1] == "e")
    full = max(r[3] for r in kinds)
    bar = lambda cls, who, v: f'<i class="{cls}" style="--v:{v / full:.4f}"><span class="sr">{who} </span>{v:.1f}</i>'
    row = lambda r, cls="": f'<li{cls}><span>{r[0]} <span class="dim">{r[1]}</span></span><div>{bar("lj", "LuaJIT", r[2])}{bar("us", "LuaJato", r[3])}</div></li>\n'
    return f'\n<ul class="speeds" style="--one:{1 / full:.4f}">\n' + "".join(row(r, ' class="sum"') for r in out) + "".join(map(row, kinds)) + "</ul>\n"

for page in site.glob("*.html"):
    old = page.read_text()
    new = re.sub(r'(<(\w+) data-n="([^"]+)"(?: data-d="(\d)")?>)[^<]*(?=</\2>)', lambda m: m[1] + text(m[3], m[4] or 2), old)
    new = re.sub(r"(<!-- BARS -->).*?(?=<!-- /BARS -->)", lambda m: m[1] + bars(), new, flags=re.S)
    if new != old: page.write_text(new); print("changed", page.name)
