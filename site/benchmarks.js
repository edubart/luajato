{
const $ = id => document.getElementById(id);
const el = (tag, text, cls) => { const e = document.createElement(tag); if (text != null) e.textContent = text; if (cls) e.className = cls; return e; };
const x = v => v == null ? "–" : v >= 100 ? v.toFixed(0) : v >= 10 ? v.toFixed(1) : v.toFixed(2);
const row = cells => { const tr = el("tr"); cells.forEach((c, i) => { const td = el("td", i ? c : null, i ? "n" : ""); if (!i) for (const part of c.split(/(?<=[\/_])/)) td.append(part, el("wbr")); tr.append(td); }); return tr; };

/* sorted bars */
const box = $("bars"), tip = el("div", null, "tip");
tip.hidden = true;
let shown = [], engine = 0, geo = null;
function draw() {
  engine = +$("engine").value;
  const at = 2 + 3 * engine, want = $("split").value, vs = engine ? "stock Lua" : "LuaJIT";
  shown = CASES.filter(c => c[at] != null && (!want || c[1] === want)).sort((a, b) => a[at] - b[at]);
  const w = box.clientWidth, h = w < 600 ? 320 : 400, left = 46, right = w - 4, top = 8, bottom = h - 8;
  const min = Math.min(0.5, shown[0][at]) / 1.15, max = Math.max(2, shown[shown.length - 1][at]) * 1.15;
  const y = v => bottom - (Math.log(v / min) / Math.log(max / min)) * (bottom - top);
  const step = (right - left) / shown.length;
  geo = {left, step, at, y};
  let s = "";
  for (const v of [0.1, 0.2, 0.5, 1, 2, 5, 10, 20, 50, 100, 200]) if (v > min && v < max)
    s += `<line x1="${left}" x2="${right}" y1="${y(v)}" y2="${y(v)}" stroke="var(${v === 1 ? "--ink" : "--line"})"/><text x="${left - 8}" y="${y(v) + 4}" text-anchor="end">${v}×</text>`;
  const bw = step > 4 ? step - 1.5 : step;
  shown.forEach((c, i) => { const a = y(c[at]), b = y(1);
    s += `<rect x="${(left + i * step).toFixed(2)}" width="${bw.toFixed(2)}" y="${Math.min(a, b).toFixed(1)}" height="${Math.max(1, Math.abs(a - b)).toFixed(1)}" fill="var(${c[at] < 1 ? "--luajit" : "--jet"})"/>`; });
  const lost = shown.filter(c => c[at] < 1).length;
  s += `<line id="hair" y1="${top}" y2="${bottom}" stroke="var(--ink)" visibility="hidden"/>`;
  box.innerHTML = `<svg viewBox="0 0 ${w} ${h}" height="${h}">${s}</svg>`;
  box.append(tip);
  tip.hidden = true;
  const out = $("count");
  out.replaceChildren();
  for (const [color, text] of [["--jet", `LuaJato faster: ${shown.length - lost}`], ["--luajit", `${vs} faster: ${lost}`]]) {
    const k = el("span", null, "key"), t = el("span", text);
    k.style.setProperty("--c", `var(${color})`); t.style.marginRight = "1.2em";
    out.append(k, t);
  }
}
let cur = 0;
function show(i) {
  cur = i = Math.max(0, Math.min(shown.length - 1, i));
  const c = shown[i], px = geo.left + (i + 0.5) * geo.step, v = c[geo.at];
  tip.replaceChildren(el("b", x(v) + "×"), el("br"), el("span", c[0] || "an unseen case, name withheld"));
  tip.hidden = false;
  tip.style.left = Math.max(0, Math.min(box.clientWidth - tip.offsetWidth, px - tip.offsetWidth / 2)) + "px";
  const h = $("hair"); h.setAttribute("x1", px); h.setAttribute("x2", px); h.setAttribute("visibility", "visible");
}
function hide() { tip.hidden = true; $("hair").setAttribute("visibility", "hidden"); }
box.addEventListener("pointermove", e => show(Math.floor((e.clientX - box.getBoundingClientRect().left - geo.left) / geo.step)));
box.addEventListener("pointerleave", hide);
box.addEventListener("blur", hide);
box.addEventListener("focus", () => { if (box.matches(":focus-visible")) show(cur); });
box.addEventListener("keydown", e => { const d = {ArrowLeft: -1, ArrowRight: 1, PageUp: -20, PageDown: 20}[e.key]; if (d) { e.preventDefault(); show(cur + d); } });
$("split").addEventListener("change", draw);
$("engine").addEventListener("change", draw);
let width = 0;
const watch = new ResizeObserver(() => { if (box.clientWidth !== width) { width = box.clientWidth; draw(); } });
watch.observe(box);

/* averages */
for (const [name, g] of [["All", "all"], ["Unseen", "evaluation"]]) {
  const l = GROUPS[g].luajit, s = GROUPS[g].stock;
  const tr = row([name, x(s[0]), x(l[0]), l[4] + " of " + l[3]]);
  $("splits").append(tr);
}

/* kinds of programs */
function compare() {
  const vs = $("versus").value, name = vs === "stock" ? "stock Lua" : "LuaJIT", forest = $("forest");
  const kinds = Object.entries(GROUPS).filter(([k, g]) => !["all", "train", "holdout", "evaluation"].includes(k) && g[vs] && g[vs][3] >= 5)
    .map(([k, g]) => [k, ...g[vs]]).sort((a, b) => b[1] - a[1]);
  const pos = v => (100 * v / kinds[0][1]).toFixed(2) + "%";
  forest.style.setProperty("--one", pos(1));
  forest.replaceChildren();
  for (const [k, mean, , , n, lost] of kinds) {
    const lane = el("span", null, "lane"), bar = el("span", null, "bar");
    bar.style.width = pos(mean);
    lane.append(bar);
    lane.title = `${x(mean)}, ${name} faster in ${lost} of ${n}`;
    const num = el("span", null, "n");
    num.append(el("b", x(mean)));
    const label = el("span", {stdlib: "standard library", runtime: "calls, objects, closures", lua55: "Lua 5.5 features"}[k] || k);
    label.append(el("span", " " + n, "dim"));
    forest.append(label, lane, num);
  }
}
$("versus").addEventListener("change", compare);
compare();

/* all cases: a click on a heading sorts by it, and a second one turns the order around */
let every = false, by = 5, dir = 1;
function list() {
  const q = $("find").value.trim().toLowerCase();
  const rows = CASES.filter(c => c[0] && c[0].toLowerCase().includes(q)).sort((a, b) =>
    (a[by] == null) - (b[by] == null) || (a[by] < b[by] ? -dir : a[by] > b[by] ? dir : 0));  // no value: always last
  $("all").replaceChildren(...rows.slice(0, every ? undefined : 25).map(c => {
    const tr = row([c[0], x(c[5]), x(c[2])]), a = el("a"), td = tr.firstChild;
    a.href = `${REPO}/blob/${BRANCH}/bench/cases/${c[8]}`;
    a.append(...td.childNodes);
    td.append(a);
    return tr;
  }));
  $("more").hidden = every || rows.length <= 25;
  $("more").textContent = `Show all ${rows.length}`;
}
const heads = document.querySelectorAll("#sort [data-col]");
for (const th of heads) th.firstChild.addEventListener("click", () => {
  const col = +th.dataset.col;
  dir = col === by ? -dir : 1;
  by = col;
  for (const o of heads) o.removeAttribute("aria-sort");
  th.setAttribute("aria-sort", dir > 0 ? "ascending" : "descending");
  list();
});
$("find").addEventListener("input", list);
$("more").addEventListener("click", () => { every = true; list(); });
list();
}
