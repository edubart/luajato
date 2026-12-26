(() => {
  "use strict";
  const $ = (id) => document.getElementById(id),
    all = (s) => [...document.querySelectorAll(s)];
  const panels = all(".experiment"),
    choices = all("[data-panel]");
  function show(key) {
    for (const panel of panels) panel.hidden = panel.id !== "study-" + key;
    for (const el of choices)
      if (el.tagName === "BUTTON")
        el.setAttribute("aria-pressed", String(el.dataset.panel === key));
  }
  for (const a of choices) a.onclick = () => show(a.dataset.panel);
  show("transfer");
  for (const b of all("[data-file]"))
    b.onclick = () => {
      const id = b.dataset.file,
        a = document.createElement("a");
      a.href = URL.createObjectURL(
        new Blob([$("file-" + id).textContent], {
          type: "text/tab-separated-values",
        }),
      );
      a.download = id + ".tsv";
      a.click();
      setTimeout(() => URL.revokeObjectURL(a.href), 2000);
    };
  for (const table of all(".scan table")) {
    const headings = [...table.tHead.rows[0].cells];
    const body = table.tBodies[0];
    headings.forEach((th, i) => {
      const button = document.createElement("button");
      button.textContent = th.textContent;
      th.replaceChildren(button);
      button.onclick = () => {
        const dir = th.getAttribute("aria-sort") === "descending" ? 1 : -1;
        for (const h of headings) h.removeAttribute("aria-sort");
        th.setAttribute("aria-sort", dir === 1 ? "ascending" : "descending");
        const sorted = [...body.rows]
          .map((row) => ({ row, text: row.cells[i].textContent }))
          .sort((a, b) => {
            const num = (s) => parseFloat(s.replaceAll(",", ""));
            const l = num(a.text),
              r = num(b.text);
            if (isNaN(l) !== isNaN(r)) return isNaN(l) ? 1 : -1;
            return dir * (isNaN(l) ? a.text.localeCompare(b.text) : l - r);
          });
        body.append(...sorted.map((o) => o.row));
        table.closest(".scan").scrollTop = 0;
      };
    });
  }
  function fields(name) {
    return $("file-" + name)
      .textContent.split("\n")
      .filter(
        (s) =>
          s &&
          !s.startsWith("#") &&
          !s.startsWith("scenario\t") &&
          !s.startsWith("case\t"),
      )
      .map((s) => s.split("\t"));
  }
  const median = (xs) => {
    xs.sort((a, b) => a - b);
    return (xs[(xs.length - 1) >> 1] + xs[xs.length >> 1]) / 2;
  };
  const blend = (arr, r) =>
    r ? arr[r - 1] : arr[0].map((_, i) => median(arr.map((a) => a[i])));
  const colors = ["#00765c", "#245eb8", "#b53a75"];
  const fmt = (v) => v.toLocaleString("en-US", { maximumFractionDigits: 2 });
  // One horizontal step represents exactly one recorded measurement window.
  function plot(id, unit, data, labels, phases) {
    const dest = $(id),
      W = 950,
      H = 260,
      l = 75,
      r = W - 26,
      t = 34,
      b = H - 31;
    const n = labels.length,
      top = Math.max(...data.flatMap((d) => d[1])) * 1.04;
    const x = (i) => l + ((r - l) * i) / (n - 1),
      y = (v) => b - (v * (b - t)) / top;
    let svg =
      '<svg role="img" tabindex="0" aria-label="' +
      unit +
      ' by workload calls. Arrow keys explore the curve." viewBox="0 0 ' +
      W +
      " " +
      H +
      '">';
    if (phases)
      phases.forEach((s, i) => {
        let start = i ? (n * i) / 4 - 0.5 : 0,
          end = i === 3 ? n - 1 : (n * (i + 1)) / 4 - 0.5;
        svg +=
          '<rect x="' +
          x(start) +
          '" y="' +
          t +
          '" height="' +
          (b - t) +
          '" width="' +
          (x(end) - x(start)) +
          '" fill="' +
          (i % 2 ? "#eef4f8" : "#f9fbfd") +
          '"/><text x="' +
          x((start + end) / 2) +
          '" y="20" text-anchor="middle">' +
          s +
          "</text>";
      });
    for (let i = 0; i <= 4; i++) {
      const v = (top * i) / 4;
      svg +=
        '<path d="M' +
        l +
        " " +
        y(v) +
        " H" +
        r +
        '" stroke="#dce4eb"/><text text-anchor="end" x="' +
        (l - 9) +
        '" y="' +
        (y(v) + 4) +
        '">' +
        fmt(v) +
        "</text>";
    }
    for (let i = 0; i <= 8; i++) {
      const j = Math.round((i * (n - 1)) / 8);
      svg +=
        '<text text-anchor="middle" x="' +
        x(j) +
        '" y="' +
        (b + 20) +
        '">' +
        labels[j] +
        "</text>";
    }
    data.forEach(([_, arr], i) => {
      svg +=
        '<polyline fill="none" stroke-linejoin="round" stroke-width="2.5" stroke="' +
        colors[i] +
        '" points="' +
        arr.map((v, j) => x(j) + "," + y(v)).join(" ") +
        '"/>';
    });
    svg += '<path class="target"/></svg>';
    dest.innerHTML =
      '<div class="legend">' +
      data
        .map(
          ([k], i) =>
            '<span style="--swatch:' + colors[i] + '">' + k + "</span>",
        )
        .join("") +
      '</div><div class="scroll chart">' +
      svg +
      '</div><output aria-live="off"></output>';
    const graph = dest.querySelector("svg"),
      out = dest.querySelector("output"),
      line = graph.querySelector(".target");
    let idx;
    function point(i) {
      idx = Math.max(0, Math.min(n - 1, i));
      line.setAttribute("d", "M" + x(idx) + " " + t + " V" + b);
      out.textContent =
        (phases ? "Request " : "Call ") +
        labels[idx] +
        "   ·   " +
        data.map(([k, a]) => k + " " + fmt(a[idx])).join("   ·   ") +
        "   " +
        unit;
    }
    graph.onpointermove = (e) => {
      const pos = new DOMPoint(e.clientX, e.clientY).matrixTransform(
        graph.getScreenCTM().inverse(),
      );
      point(Math.round(((pos.x - l) / (r - l)) * (n - 1)));
    };
    graph.onkeydown = (e) => {
      if (e.key === "ArrowRight" || e.key === "ArrowLeft") {
        e.preventDefault();
        point(idx + (e.key === "ArrowRight" ? 1 : -1));
      }
    };
    point(n - 1);
  }
  const life = fields("long").concat(fields("short"));
  function horizon() {
    const id = $("life-case").value,
      r = +$("life-round").value,
      total = $("life-mode").value === "total";
    const selected = life.filter((a) => a[0] === id),
      calls = +selected[0][8],
      data = [];
    for (const [e, name] of [
      ["qlua", "QLua"],
      ["luajit", "LuaJIT"],
      ["tier1", "Tier 1"],
    ]) {
      let arr = [];
      for (const row of selected.filter((row) => row[4] === e)) {
        let sum = +row[6];
        const values = row[9]
          .split(",")
          .map((v) => (total ? (sum += +v) / 1000 : +v / calls));
        if (total) values.unshift(+row[6] / 1000);
        arr[+row[5] - 1] = values;
      }
      if (arr.length) data.push([name, blend(arr, r)]);
    }
    const labels = data[0][1].map((_, i) => 1 + calls * (i + (total ? 0 : 1)));
    plot("life-plot", total ? "ms total" : "µs / call", data, labels);
    $("life-label").textContent =
      "Invocation count on the horizontal axis. " +
      calls +
      " calls per block. " +
      (total
        ? "Includes the first invocation."
        : "The first invocation precedes the first block.") +
      " Point or use the arrow keys to inspect individual checkpoints.";
  }
  for (const name of ["life-mode", "life-round", "life-case"])
    $(name).onchange = horizon;
  horizon();
  let activity;
  function changeSet() {
    const prefix = $("app-set").value;
    activity = ["sessions", "control"].map((name) => fields(prefix + name));
    const opts = $("app-round");
    opts.replaceChildren(new Option("Median by window", "0"));
    for (const row of activity[0])
      if (row[0] === "checkout" && row[1] === "qlua" && row[4] === "steady")
        opts.add(new Option("Seed " + row[3], row[2]));
    sessions();
  }
  const captions = {
    checkout: "dkjson carts and customer spending totals",
    simulation: "middleclass and lume vehicle updates",
    storefront: "ETLua template caching",
    inventory: "SLAXML inventory changes",
  };
  function sessions() {
    const s = $("activity").value,
      e = $("app-engine").value,
      r = +$("app-round").value;
    let width;
    const data = activity.map((a, i) => {
      let arr = [];
      for (const row of a)
        if (row[0] === s && row[1] === e) {
          width = +row[6];
          (arr[+row[2] - 1] ??= []).push(
            ...row[7].split(",").map((v) => +v / width),
          );
        }
      return [i ? "Steady control" : "Changing requests", blend(arr, r)];
    });
    plot(
      "app-plot",
      "µs / request",
      data,
      data[0][1].map((_, i) => (i + 1) * width),
      ["Steady", "Surge", "Mixed", "Return"],
    );
    $("app-label").textContent =
      captions[s] +
      ". Each point covers " +
      width +
      " requests. The horizontal axis shows request count. Phases refer to the changing workload. The control repeats steady requests throughout.";
  }
  for (const name of ["activity", "app-engine", "app-round"])
    $(name).onchange = sessions;
  $("app-set").onchange = changeSet;
  changeSet();
})();
