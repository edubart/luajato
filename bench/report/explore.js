(() => {
  "use strict";
  const $ = (id) => document.getElementById(id);
  const raw = $("raw").textContent,
    trace = $("trace").textContent,
    study = $("thresholds").textContent;
  const titles = {
    qlua: "QLua",
    stock: "Lua 5.5",
    luajit: "LuaJIT",
    tier1: "Tier 1",
    off: "Interpreter",
    pgo: "PGO",
  };
  const palette = {
    qlua: "#00765c",
    stock: "#b65626",
    luajit: "#1d5db0",
    tier1: "#bb3c77",
    off: "#637389",
    pgo: "#6d41ba",
  };
  const table = $("workloads"),
    body = table.tBodies[0],
    rows = [...body.rows];
  const input = $("search"),
    cat = $("category"),
    split = $("split"),
    view = $("view"),
    metric = $("metric");
  const median = (values) => {
    const a = [...values].sort((x, y) => x - y),
      m = Math.floor(a.length / 2);
    return a.length % 2 ? a[m] : (a[m - 1] + a[m]) / 2;
  };
  function summarize(values) {
    const t = median(values);
    return {
      t,
      mad: t ? (100 * median(values.map((x) => Math.abs(x - t)))) / t : null,
      values,
    };
  }
  function parse(tsv) {
    const cases = new Map();
    for (const line of tsv.split("\n")) {
      if (!line || line.startsWith("#") || line.startsWith("case\t")) continue;
      const [id, split, compat, cpu, e, round, cold, a, b, times] =
        line.split("\t");
      if (!cases.has(id))
        cases.set(id, { id, split, compat, cpu, engines: {} });
      const engines = cases.get(id).engines;
      const d = (engines[e] ??= {
        first: [],
        early: [],
        warm: [],
        batches: [],
        counts: [],
        calibration: [],
      });
      const r = +round - 1;
      d.first[r] = times ? +cold : +cold * 1e6;
      d.counts[r] = times ? +b : +a;
      d.calibration[r] = times ? +a : null;
      const batches = times
        ? times.split(",").map((x) => +x / b)
        : [(b * 1e6) / a];
      d.batches[r] = batches;
      d.early[r] = batches[0];
      d.warm[r] = median(batches.slice(-3));
    }
    for (const c of cases.values())
      for (const d of Object.values(c.engines)) {
        d.timeline = d.batches[0].map((_, i) =>
          median(d.batches.map((a) => a[i])),
        );
        for (const m of ["first", "early", "warm"]) d[m] = summarize(d[m]);
      }
    return cases;
  }
  const cases = parse(raw);
  const engines = Object.keys(titles).filter((e) =>
    raw
      .match(/^# rounds=.* engines=(\S+) /m)[1]
      .split(",")
      .includes(e),
  );
  for (const row of rows) cases.get(row.dataset.id).trend = row.dataset.trend;
  const fmtters = new Map();
  function fmt(x, d = 3) {
    if (x == null || !Number.isFinite(x)) return "—";
    if (!fmtters.has(d))
      fmtters.set(
        d,
        new Intl.NumberFormat("en-US", {
          minimumFractionDigits: d,
          maximumFractionDigits: d,
        }),
      );
    return fmtters.get(d).format(x);
  }
  const speed = (x) => (x == null ? "—" : fmt(x, x < 0.01 ? 4 : 2) + "×");
  const color = (x) =>
    x == null ? "muted" : x > 1.02 ? "up" : x < 0.98 ? "down" : "neutral";
  const ratio = (x) =>
    '<strong class="' + color(x) + '">' + speed(x) + "</strong>";
  const compilerLabels = [
    "Case",
    "Calls",
    trace.includes("# stats_clock process-cpu") ? "Tier 1 CPU ms" : "Tier 1 ms",
    trace.includes("# stats_clock process-cpu") ? "Tier 2 CPU ms" : "Tier 2 ms",
    "Tier 2 KiB",
    "Compiled",
    "Recompiled",
    "Rejected",
    "Inlined",
    "Entries",
    "Entries / call",
    "Deopts",
    "Per 1k",
    "RSS MiB",
    "Common reason",
  ];
  const timeLabels = [...table.querySelectorAll("th button")].map((b) =>
    b.textContent.slice(0, -2),
  );
  const divide = (v, n) => (v == null ? null : v / n);
  for (const line of trace.split("\n")) {
    if (!line || line.startsWith("#") || line.startsWith("case\t")) continue;
    const t = line
      .split("\t")
      .map((x, i) => (x === "-" ? null : i === 0 || i === 12 ? x : +x));
    const [
      id,
      count,
      rss,
      candidates,
      compiled,
      rejected,
      entries,
      deopts,
      inlined,
      inlEntries,
      versions,
      bytes,
      reason,
      pieces1,
      bytes1,
      ns1,
      pieces2,
      bytes2,
      ns2,
    ] = t;
    const c = cases.get(id);
    c.compiler = [
      id,
      count,
      divide(ns1, 1e6),
      divide(ns2, 1e6),
      bytes / 1024,
      compiled,
      versions,
      rejected,
      inlined,
      entries,
      entries / count,
      deopts,
      entries ? (1000 * deopts) / entries : null,
      divide(rss, 1024),
      reason,
    ];
    c.extra = [
      candidates,
      inlEntries,
      pieces1,
      divide(bytes1, 1024),
      pieces2,
      divide(bytes2, 1024),
    ];
  }
  let sort = 0,
    dir = 1,
    compiler = false,
    labels,
    columns;
  function value(c, e, m = metric.value) {
    const q = c.engines.qlua[m].t,
      b = c.engines[e]?.[m].t;
    if (!q || !b) return null;
    return e === "pgo" ? q / b : b / q;
  }
  for (const [key, engine] of Object.entries({
    gap: "luajit",
    stock: "stock",
    tier1: "tier1",
    off: "off",
    pgo: "pgo",
    recover: "luajit",
    reverse: "luajit",
  })) {
    if (!engines.includes(engine))
      view.querySelector('[value="' + key + '"]').remove();
  }
  if (!$("libs").querySelector("tbody tr")) $("libs").hidden = true;
  if (!document.querySelector(".trends button"))
    document.querySelector(".trend-panel").hidden = true;
  function counter(value, i) {
    return typeof value === "string"
      ? value
      : fmt(value, [2, 3, 4, 10, 12, 13].includes(i) ? 2 : 0);
  }
  function render() {
    labels = compiler ? compilerLabels : timeLabels;
    const header = table.tHead.rows[0];
    header.innerHTML = labels
      .map(
        (name, i) =>
          '<th><button data-col="' + i + '">' + name + "</button></th>",
      )
      .join("");
    columns = [...header.querySelectorAll("button")];
    columns.forEach(
      (b, i) =>
        (b.onclick = () => {
          dir = sort === i ? -dir : 1;
          sort = i;
          reorder();
        }),
    );
    for (const row of rows) {
      const c = cases.get(row.dataset.id);
      const q = c.engines.qlua[metric.value];
      while (row.cells.length > 1) row.deleteCell(-1);
      const add = (text) => (row.insertCell().textContent = text);
      if (compiler) {
        row.values = c.compiler || [
          c.id,
          ...Array(labels.length - 1).fill(null),
        ];
        for (let i = 1; i < labels.length; i++) add(counter(row.values[i], i));
      } else {
        row.values = [c.id, q.t, q.mad];
        add(fmt(q.t));
        add(q.mad == null ? "—" : fmt(q.mad, 1) + "%");
        for (const e of engines.slice(1)) {
          const x = c.engines[e]?.[metric.value].t,
            r = value(c, e);
          add(fmt(x));
          row.insertCell().innerHTML = ratio(r);
          row.values.push(x, r);
        }
      }
    }
  }
  function matches(c) {
    if (
      split.value === "reserved"
        ? c.split === "train"
        : split.value && c.split !== split.value
    )
      return false;
    if (cat.value && !c.id.startsWith(cat.value + "/")) return false;
    if (
      !input.value
        .toLowerCase()
        .trim()
        .split(/\s+/)
        .every((word) => c.id.includes(word))
    )
      return false;
    switch (view.value) {
      case "modern":
        return c.compat === "55";
      case "shared":
        return c.compat === "all";
      case "gap":
        return (value(c, "luajit") ?? 1) < 1;
      case "tier1":
      case "off":
      case "stock":
      case "pgo":
        return (value(c, view.value) ?? 1) < 1;
      case "noise":
        return c.engines.qlua[metric.value].mad > 5;
      case "warming":
      case "degrading":
      case "variable":
      case "level":
        return c.trend === view.value;
      case "recover":
        return (
          value(c, "luajit", "first") > 0 &&
          value(c, "luajit", "first") < 1 &&
          value(c, "luajit", "warm") > 1
        );
      case "reverse":
        return (
          value(c, "luajit", "early") > 1 && value(c, "luajit", "warm") < 1
        );
      default:
        return true;
    }
  }
  function refresh() {
    const selection = [];
    for (const row of rows) {
      const c = cases.get(row.dataset.id);
      row.hidden = !matches(c);
      if (!row.hidden) selection.push(c);
    }
    const text = [selection.length + " of " + rows.length + " cases"];
    const dist = $("distribution");
    dist.replaceChildren();
    for (const e of engines.slice(1)) {
      const a = selection.map((c) => value(c, e)).filter((x) => x != null);
      if (a.length) {
        const label = e === "pgo" ? "PGO gain" : "vs " + titles[e];
        text.push(
          label +
            " " +
            speed(Math.exp(a.reduce((s, x) => s + Math.log(x), 0) / a.length)) +
            " (" +
            a.length +
            ")",
        );
        const leads = a.filter((x) => x > 1.02).length;
        const lags = a.filter((x) => x < 0.98).length;
        const close = a.length - leads - lags;
        const item = document.createElement("div");
        item.className = "spread";
        item.innerHTML =
          "<b>" +
          label +
          '</b><div class="stack" aria-hidden="true"><i style="width:' +
          (100 * lags) / a.length +
          '%"></i><i style="width:' +
          (100 * close) / a.length +
          '%"></i><i style="width:' +
          (100 * leads) / a.length +
          '%"></i></div><span><b class="down">' +
          lags +
          " behind</b> · " +
          close +
          ' close · <b class="up">' +
          leads +
          " ahead</b></span>";
        dist.append(item);
      }
    }
    $("selection").textContent = text.join("   ·   ");
    $("explorer").scrollTop = 0;
  }
  function reorder() {
    rows.sort((a, b) => {
      const x = a.values[sort],
        y = b.values[sort];
      if (x == null || y == null) return Number(x == null) - Number(y == null);
      return dir * (typeof x === "string" ? x.localeCompare(y) : x - y);
    });
    body.append(...rows);
    columns.forEach((btn, i) => {
      btn.textContent =
        labels[i] + (sort === i ? (dir === 1 ? " ↑" : " ↓") : " ↕");
      if (sort === i)
        btn.parentElement.setAttribute(
          "aria-sort",
          dir === 1 ? "ascending" : "descending",
        );
      else btn.parentElement.removeAttribute("aria-sort");
    });
    refresh();
  }
  const modes = [...$("mode").querySelectorAll(".seg button")];
  $("mode").hidden = !trace;
  function setMode(enabled) {
    compiler = enabled;
    modes.forEach((btn, i) =>
      btn.setAttribute("aria-pressed", enabled === (i === 1)),
    );
    $("trace-help").hidden = !compiler;
    dir = compiler ? -1 : 1;
    sort = compiler ? 3 : 0;
    $("explorer").scrollLeft = 0;
    render();
    reorder();
  }
  modes.forEach((btn, i) => (btn.onclick = () => setMode(i === 1)));
  for (const btn of document.querySelectorAll(".trends button"))
    btn.onclick = () => {
      reset();
      view.value = btn.dataset.view;
      refresh();
      location.hash = "cases";
    };
  input.oninput = refresh;
  for (const el of [cat, split, view]) el.onchange = refresh;
  metric.onchange = () => {
    render();
    reorder();
  };
  function reset() {
    input.value = cat.value = split.value = view.value = "";
    metric.value = "warm";
    setMode(false);
  }
  $("reset").onclick = reset;
  for (const a of document.querySelectorAll(".jump"))
    a.onclick = () => {
      reset();
      input.value = a.dataset.filter;
      refresh();
    };
  const tabs = [...$("group-toggle").querySelectorAll("button")];
  function groups(idx) {
    $("categories-table").hidden = idx !== 0;
    $("areas-table").hidden = idx !== 1;
    tabs.forEach((b, i) => b.setAttribute("aria-pressed", idx === i));
  }
  tabs.forEach((b, i) => (b.onclick = () => groups(i)));
  groups(0);
  for (const cell of document.querySelectorAll(".groups td strong")) {
    const n = parseFloat(cell.textContent);
    if (!Number.isFinite(n)) continue;
    const len = Math.min(50, Math.abs(Math.log2(n)) * 12.5);
    const bar = document.createElement("span");
    bar.className = "bar";
    bar.title = "Log scale from 1/16× to 16×. Center = parity.";
    bar.innerHTML =
      '<i class="' +
      (n < 1 ? "neg" : "") +
      '" style="width:' +
      len +
      "%;left:" +
      (n < 1 ? 50 - len : 50) +
      '%"></i>';
    cell.before(bar);
  }
  function download(tsv, filename) {
    const url = URL.createObjectURL(
      new Blob([tsv], { type: "text/tab-separated-values" }),
    );
    const link = document.createElement("a");
    link.href = url;
    link.download = filename;
    link.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  }
  $("export").onclick = () => download(raw, "qlua-bench.tsv");
  $("export-study").onclick = () => download(study, "fixed-calls.tsv");
  $("export-trace").onclick = () => download(trace, "diagnostics.tsv");
  if ($("counter-raw"))
    $("export-hw").onclick = () =>
      download($("counter-raw").textContent, "metrics.tsv");
  function plot(target, c, xLabels, logarithmic, xTitle, order = engines) {
    // Each point is the median for this batch position across fresh processes.
    const width = 900,
      height = 280,
      left = 86,
      right = 28,
      top = 24,
      bottom = 54;
    const active = order.filter((e) => c.engines[e]);
    const all = active.flatMap((e) => c.engines[e].timeline);
    const transform = logarithmic ? Math.log : (x) => x;
    const hi = transform(Math.max(...all) * 1.08);
    const lo = logarithmic ? transform(Math.min(...all) * 0.9) : 0;
    const x = (i) =>
      left + ((width - left - right) * i) / Math.max(1, xLabels.length - 1);
    const y = (v) =>
      top + ((height - top - bottom) * (hi - transform(v))) / (hi - lo);
    let svg =
      '<svg role="img" aria-label="CPU microseconds per call for ' +
      c.id +
      '" viewBox="0 0 ' +
      width +
      " " +
      height +
      '">';
    for (let i = 0; i <= 4; ++i) {
      const v = lo + ((hi - lo) * i) / 4;
      const tick = logarithmic ? Math.exp(v) : v;
      const pos = y(tick);
      svg +=
        '<path stroke="#dde6ec" d="M' +
        left +
        " " +
        pos +
        "H" +
        (width - right) +
        '"/><text text-anchor="end" x="' +
        (left - 10) +
        '" y="' +
        (pos + 4) +
        '">' +
        fmt(tick, tick < 10 ? 2 : tick < 100 ? 1 : 0) +
        "</text>";
    }
    svg +=
      '<text x="' +
      left +
      '" y="14">µs / call' +
      (logarithmic ? " · log scale" : "") +
      "</text>";
    for (let i = 0; i < xLabels.length; i++) {
      if (i % Math.ceil(xLabels.length / 16) !== 0 && i !== xLabels.length - 1)
        continue;
      svg +=
        '<text x="' +
        x(i) +
        '" y="' +
        (height - 31) +
        '" text-anchor="middle">' +
        xLabels[i] +
        "</text>";
    }
    svg +=
      '<text text-anchor="middle" x="' +
      (width + left - right) / 2 +
      '" y="' +
      (height - 5) +
      '">' +
      xTitle +
      "</text>";
    for (const e of active.slice().reverse()) {
      const points = c.engines[e].timeline;
      svg +=
        '<g data-engine="' +
        e +
        '" fill="' +
        palette[e] +
        '"><polyline fill="none" stroke="' +
        palette[e] +
        '" stroke-width="' +
        (e === "qlua" ? 3.7 : 2.1) +
        '" points="' +
        points.map((v, i) => x(i) + "," + y(v)).join(" ") +
        '"/>';
      points.forEach(
        (v, i) =>
          (svg +=
            '<circle cx="' +
            x(i) +
            '" cy="' +
            y(v) +
            '" r="4" stroke="#fff"><title>' +
            titles[e] +
            " · " +
            xLabels[i] +
            " · " +
            fmt(v) +
            " µs</title></circle>"),
      );
      svg += "</g>";
    }
    target.innerHTML =
      '<div class="legend">' +
      active
        .map(
          (e) =>
            '<button aria-pressed="true" style="--swatch:' +
            palette[e] +
            '" data-series="' +
            e +
            '">' +
            titles[e] +
            "</button>",
        )
        .join("") +
      '</div><div class="scroll chart">' +
      svg +
      "</svg></div>";
    for (const button of target.querySelectorAll("[data-series]"))
      button.onclick = () => {
        const show = button.getAttribute("aria-pressed") !== "true";
        button.setAttribute("aria-pressed", String(show));
        target.querySelector(
          '[data-engine="' + button.dataset.series + '"]',
        ).style.display = show ? "" : "none";
      };
  }
  function tableHTML(columns, rows) {
    return (
      "<table><thead><tr>" +
      columns.map((h) => "<th>" + h + "</th>").join("") +
      "</tr></thead><tbody>" +
      rows
        .map(
          (r) => "<tr>" + r.map((v) => "<td>" + v + "</td>").join("") + "</tr>",
        )
        .join("") +
      "</tbody></table>"
    );
  }
  if (study) {
    const fixed = parse(study);
    const variants = [];
    const colors = ["#b65626", "#1d5db0", "#6d41ba", "#bb3c77", "#637389"];
    for (const script of document.querySelectorAll("script[data-threshold]")) {
      const n = script.dataset.threshold;
      const key = "threshold_" + n;
      const data = parse(script.textContent);
      for (const [id, c] of fixed) c.engines[key] = data.get(id).engines.qlua;
      titles[key] = "Threshold " + n;
      palette[key] = colors[variants.length % colors.length];
      variants.push(key);
      const button = document.createElement("button");
      button.className = "outline";
      button.textContent = n + " TSV ↓";
      button.onclick = () =>
        download(script.textContent, "threshold-" + n + ".tsv");
      $("sweep-files").append(" ", button);
    }
    $("comparison-label").hidden = !variants.length;
    if (variants.length) $("comparison").value = "thresholds";
    const select = $("study-select");
    for (const id of [...fixed.keys()].sort()) select.add(new Option(id, id));
    $("study").hidden = false;
    function showStudy() {
      const c = fixed.get(select.value);
      const d = c.engines.qlua;
      const sweep = $("comparison").value === "thresholds";
      const order = sweep ? ["qlua", ...variants] : engines;
      $("sweep-info").hidden = !sweep;
      const xs = d.timeline.map((_, i) => (i + 1) * d.counts[0]);
      plot(
        $("study-chart"),
        c,
        xs,
        $("scale").value === "log",
        "Calls after the first invocation",
        order,
      );
      const data = [];
      for (const e of order.filter((e) => c.engines[e])) {
        const a = c.engines[e],
          early = a.timeline[0],
          late = a.warm.t;
        const row = [
          sweep && e === "qlua" ? "QLua defaults" : titles[e],
          fmt(early),
          fmt(late),
          ratio(early / late),
          ratio(late / d.warm.t),
        ];
        if (sweep) {
          const i = a.timeline.findIndex(
            (t, j, ts) => t >= 2 * early && ts[j + 1] >= 2 * early,
          );
          row.push(i < 0 ? "—" : xs[i] - d.counts[0] + 1 + "–" + xs[i]);
        }
        data.push(row);
      }
      $("study-data").innerHTML = tableHTML(
        [
          sweep ? "Setting" : "Engine",
          "Block 1 µs",
          "Last three µs",
          "Speed change",
          sweep ? "Default vs setting" : "QLua vs engine",
          ...(sweep ? ["First 2× pair starts at"] : []),
        ],
        data,
      );
    }
    select.onchange =
      $("scale").onchange =
      $("comparison").onchange =
        showStudy;
    showStudy();
  }
  function inspect(c) {
    $("detail-title").textContent = c.id;
    const active = engines.filter((e) => c.engines[e]);
    const d = c.engines.qlua,
      steps = d.timeline.length;
    const config = raw.match(/^# rounds=(\d+) ms=(\d+) seed=(\d+)/m);
    const protocol = raw.match(
      /^# protocol=2 batches=(\d+) calls=(\d+) input=(\w+) data=(\d+)/m,
    );
    const threshold = raw.match(/^# threshold (\d+)$/m)?.[1];
    let cmd =
      "./run.sh time --match '^" +
      c.id.replaceAll("-", "%-") +
      "$' --engines " +
      active.join(",");
    if (config)
      cmd +=
        " --rounds " +
        config[1] +
        " --ms " +
        config[2] +
        " --seed " +
        config[3];
    if (protocol) {
      cmd += " --batches " + protocol[1];
      if (+protocol[2]) cmd += " --calls " + protocol[2];
      if (protocol[3] !== "fixed")
        cmd += " --input " + protocol[3] + " --data " + protocol[4];
    }
    if (threshold) cmd += " --threshold " + threshold;
    const trend = {
      warming: "Warming up",
      degrading: "Degrading",
      level: "No large shift",
      variable: "Variable tail",
    };
    let html =
      "<p>" +
      c.split +
      " · " +
      (c.compat === "55" ? "Lua 5.5" : "Portable") +
      " · " +
      (c.cpu === "-" ? "Unpinned" : "CPU " + c.cpu) +
      " · " +
      (trend[c.trend] || "Single batch") +
      "</p>";
    if (steps > 1)
      html +=
        '<h3>Median time by batch</h3><div id="detail-chart"></div><p class="note">Toggle an engine in the legend to hide it. In adaptive runs each engine calibrates its own number of calls per batch.</p>';
    const summary = active.map((e) => {
      const a = c.engines[e];
      return [
        titles[e],
        fmt(a.first.t),
        fmt(a.early.t),
        fmt(a.warm.t),
        ratio(a.early.t / a.warm.t),
        fmt(a.warm.mad, 1) + "%",
      ];
    });
    html +=
      '<h3>CPU time in microseconds</h3><div class="scroll mini">' +
      tableHTML(
        ["Engine", "First call", "Early", "Late", "Early ÷ late", "Late MAD"],
        summary,
      ) +
      "</div>";
    if (window.hardwareDetail) html += window.hardwareDetail(c.id);
    if (c.compiler) {
      const a = c.compiler;
      html += '<h3>Separate QLua replay</h3><div class="counters">';
      for (let i = 1; i < a.length; ++i)
        html += "<div><small>" + compilerLabels[i] + "</small><b></b></div>";
      html +=
        '</div><p class="note">Calls include setup invocations used for calibration. The first-round schedule is replayed. Compiled, recompiled, rejected, inlined and entry counts refer to Tier 2. Entries per call divides total entries by scheduled calls, including calibration. Per 1k means deoptimizations per 1,000 entries. The common reason is the most frequent logged fallback or rejection. Cost-build events can differ from the release trace.</p>';
      html +=
        '<div class="scroll mini">' +
        tableHTML(
          [
            "Candidates",
            "Inline entries",
            "T1 pieces",
            "T1 KiB",
            "T2 pieces (cost)",
            "T2 KiB (cost)",
          ],
          [c.extra.map((v, i) => fmt(v, i === 3 || i === 5 ? 2 : 0))],
        ) +
        "</div>";
    }
    for (const m of ["warm", "first"]) {
      const rounds = d[m].values.map((_, i) => [
        i + 1,
        ...active.map((e) => fmt(c.engines[e][m].values[i])),
      ]);
      rounds.push([
        "Median",
        ...active.map((e) => "<b>" + fmt(c.engines[e][m].t) + "</b>"),
      ]);
      html +=
        "<h3>" +
        (m === "warm" ? "Late batches" : "First invocation") +
        '</h3><div class="scroll mini">' +
        tableHTML(["Round", ...active.map((e) => titles[e])], rounds) +
        "</div>";
    }
    if (steps > 1) {
      const all = [];
      for (const e of active)
        c.engines[e].batches.forEach((a, i) =>
          all.push([
            titles[e],
            i + 1,
            c.engines[e].calibration[i],
            c.engines[e].counts[i],
            ...a.map((v) => fmt(v)),
          ]),
        );
      html +=
        '<details><summary>All batches · CPU µs per invocation</summary><div class="scroll mini">' +
        tableHTML(
          [
            "Engine",
            "Round",
            "Calibration calls",
            "Calls/block",
            ...d.timeline.map((_, i) => i + 1),
          ],
          all,
        ) +
        "</div></details>";
    }
    html +=
      '<h3>Repeat this workload</h3><p class="note">Run from the suite directory. Add paths to the same executables and CPU pinning as appropriate.</p><p class="rerun"><code id="rerun-cmd"></code></p>';
    $("detail").innerHTML = html;
    $("rerun-cmd").textContent = cmd;
    if (c.compiler)
      $("detail")
        .querySelectorAll(".counters b")
        .forEach(
          (el, i) => (el.textContent = counter(c.compiler[i + 1], i + 1)),
        );
    if (steps > 1)
      plot(
        $("detail-chart"),
        c,
        d.timeline.map((_, i) => i + 1),
        true,
        "Measured batch",
      );
    $("inspect").showModal();
    $("inspect").scrollTop = 0;
  }
  body.onclick = (event) => {
    const btn = event.target.closest(".inspect");
    if (btn) inspect(cases.get(btn.closest("tr").dataset.id));
  };
  document.addEventListener("click", (event) => {
    const btn = event.target.closest("[data-open]");
    if (btn) inspect(cases.get(btn.dataset.open));
  });
  $("close").onclick = () => $("inspect").close();
  render();
  reorder();
  document.documentElement.classList.add("js");
})();
