(() => {
  "use strict";
  const $ = (id) => document.getElementById(id);
  const engine = $("hw-engine"),
    base = $("hw-base"),
    search = $("hw-search"),
    grid = $("hw-grid");
  const names = Object.fromEntries(
    [...engine.options].map((o) => [o.value, o.text]),
  );
  const [header, ...lines] = $("counter-medians").textContent.split("\n");
  const keys = header.split("\t");
  const whole = keys.includes("process_cpu_us");
  const rows = lines.map((line) => {
    const [id, e, calls, cpu, pmu, ...values] = line.split("\t");
    const row = { id, e, calls: +calls, cpu, pmu };
    keys.forEach(
      (key, i) => (row[key] = values[i] === "-" ? null : +values[i]),
    );
    if (row.peak_kib != null) row.peak_mib = row.peak_kib / 1024;
    if (row.process_peak_kib != null)
      row.process_peak_mib = row.process_peak_kib / 1024;
    return row;
  });
  const labels = {
    cpu_us: "CPU µs/call",
    process_cpu_us: "Process CPU µs",
    process_peak_mib: "Exit peak MiB",
    cycles: "Cycles",
    instructions: "Instructions",
    ipc: "IPC",
    peak_mib: "Peak MiB",
    cache_misses: "Cache misses",
    cache_mpki: "Cache MPKI",
    branch_misses: "Branch misses",
    branch_mpki: "Branch MPKI",
    cache_refs: "Cache refs",
    cache_pct: "Cache miss %",
    calls: "Calls",
  };
  const cols = Object.keys(labels).filter((k) =>
    rows.some((r) => r[k] != null),
  );
  const number = new Intl.NumberFormat("en-US", { maximumFractionDigits: 2 });
  function format(x) {
    if (x == null) return "—";
    return x > 0 && x < 0.01 ? x.toPrecision(2) : number.format(x);
  }
  function cells(row, relative = false) {
    return cols
      .map(
        (k) =>
          "<td>" +
          format(row[k]) +
          (relative && k !== "calls" && row[k] != null ? "×" : "") +
          "</td>",
      )
      .join("");
  }
  window.hardwareDetail = (id) => {
    const series = rows.filter((row) => row.id === id);
    if (!series.length) return "";
    const { cpu, pmu, calls } = series[0];
    return (
      "<h3>Equal work · CPU " +
      cpu +
      (pmu === "-" ? "" : " · " + pmu) +
      '</h3><div class="scroll mini hw-detail"><table><thead><tr><th>Engine</th>' +
      cols.map((k) => "<th>" + labels[k] + "</th>").join("") +
      "</tr></thead><tbody>" +
      series
        .map((r) => "<tr><td>" + names[r.e] + "</td>" + cells(r) + "</tr>")
        .join("") +
      '</tbody></table></div><p class="note">Separate replay with ' +
      number.format(calls + 1) +
      " warmup calls. " +
      (whole
        ? "Hyperfine counters cover the entire process. Exit peak includes verification."
        : "CPU time and counts are per measured call.") +
      " Peak RSS covers the process through measurement. MPKI means misses per thousand instructions.</p>"
    );
  };
  let key = "cpu_us",
    direction = -1;
  function render() {
    for (const option of base.options)
      option.disabled = option.value === engine.value;
    if (base.value === engine.value) base.value = "";
    const term = search.value.toLowerCase().trim();
    let data = rows.filter((r) => r.e === engine.value && r.id.includes(term));
    if (base.value) {
      const peers = new Map(
        rows.filter((r) => r.e === base.value).map((r) => [r.id, r]),
      );
      data = data
        .filter((r) => peers.has(r.id))
        .map((r) => {
          const peer = peers.get(r.id),
            value = { ...r };
          for (const k of cols)
            if (k !== "calls")
              value[k] = peer[k] > 0 && r[k] != null ? r[k] / peer[k] : null;
          return value;
        });
    }
    data.sort((a, b) => {
      if (a[key] == null || b[key] == null)
        return (a[key] == null) - (b[key] == null);
      return (
        direction * (key === "id" ? a.id.localeCompare(b.id) : a[key] - b[key])
      );
    });
    $("hw-count").textContent =
      names[engine.value] +
      (base.value
        ? " ÷ " +
          names[base.value] +
          " · above 1× means higher · calls shown as counts"
        : "") +
      " · " +
      data.length +
      " workloads · sorted by " +
      (labels[key] || "workload");
    grid.innerHTML =
      "<table><thead><tr>" +
      ["id", ...cols]
        .map((k) => {
          const attr =
            k === key
              ? ' aria-sort="' +
                (direction === 1 ? "ascending" : "descending") +
                '"'
              : "";
          const arrow = k === key ? (direction === 1 ? " ↑" : " ↓") : "";
          return (
            "<th" +
            attr +
            '><button data-sort="' +
            k +
            '">' +
            (labels[k] || "Workload") +
            arrow +
            "</button></th>"
          );
        })
        .join("") +
      "</tr></thead><tbody>" +
      data
        .map(
          (r) =>
            '<tr><td><button class="inspect" data-open="' +
            r.id +
            '">' +
            r.id +
            "</button></td>" +
            cells(r, !!base.value) +
            "</tr>",
        )
        .join("") +
      "</tbody></table>";
  }
  grid.addEventListener("click", (event) => {
    const next = event.target.dataset.sort;
    if (!next) return;
    direction = next === key ? -direction : next === "id" ? 1 : -1;
    key = next;
    render();
    grid.scrollTop = 0;
    grid.querySelector("[aria-sort] button").focus({ preventScroll: true });
  });
  engine.onchange = base.onchange = search.oninput = render;
  render();
})();
