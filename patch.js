{
  // The bytes are from a function that the JIT compiled (LUA_JIT_DUMP); {n} is a hole.
  const code = [
    ["movzx eax, byte [b+8]", "first's type", "41 0f b6 86 {b8}"],
    ["cmp   al, 3", "", "3c 03"],
    ["jne   slower", "no integer", "0f 85 fe 04 00 00"],
    ["movzx eax, byte [c+8]", "second's type", "41 0f b6 86 {c8}"],
    ["cmp   al, 3", "", "3c 03"],
    ["jne   slower", "no integer", "0f 85 58 05 00 00"],
    ["mov   rax, [c]", "the second", "49 8b 86 {c0}"],
    ["add   rax, [b]", "plus the first", "49 03 86 {b0}"],
    ["mov   byte [a+8], 3", "an integer", "41 c6 86 {a8} 03"],
    ["mov   [a], rax", "store it", "49 89 86 {a0}"],
  ];
  const sel = {a: document.getElementById("ra"), b: document.getElementById("rb"), c: document.getElementById("rc")};
  const start = {a: 2, b: 0, c: 1};
  for (const k in sel) {
    for (let i = 0; i < 24; i++) sel[k].add(new Option("R[" + i + "]", i, false, i === start[k]));
    sel[k].addEventListener("change", draw);
  }
  function offset(k, n) { return 16 * sel[k].value + n; }
  function draw() {
    const out = document.getElementById("bytes");
    out.replaceChildren(...code.map(([asm, what, bytes]) => {
      const row = document.createElement("div"), left = document.createElement("span"), right = document.createElement("span"), note = document.createElement("i");
      row.className = "row";
      left.textContent = asm.replace(/\[([abc])(\+8)?\]/, (_, k, plus) => "[r14+" + offset(k, plus ? 8 : 0) + "]");
      for (const part of bytes.split(/(\{..\})/)) {
        const hole = part.match(/^\{(.)(.)\}$/);
        if (!hole) { right.append(part); continue; }
        const v = offset(hole[1], +hole[2]), b = document.createElement("span");
        b.className = "hole";
        b.textContent = [0, 8, 16, 24].map(s => (v >> s & 255).toString(16).padStart(2, "0")).join(" ");
        right.append(b);
      }
      if (window.colourAll) colourAll(left, "asm");  // (not in older browsers)
      note.textContent = what;
      row.append(left, right, note);
      return row;
    }));
  }
  draw();
}
