-- train
local M = {}

-- Value numbering with commutative and ordered operators. Build one register
-- program for many expressions and compare its outputs with direct evaluation.
function M.value_numbering()
  local by_op, code, outputs = {}, {}, {}
  local function emit(op, a, b)
    if (op == "+" or op == "*") and a > b then
      a, b = b, a
    end
    local bucket = by_op[op]
    if not bucket then
      bucket = {}
      by_op[op] = bucket
    end
    if not bucket[a] then
      bucket[a] = {}
    end
    local found = bucket[a][b]
    if found then
      return found
    end
    local reg = #code + 1
    bucket[a][b] = reg
    code[reg] = { op = op, a = a, b = b }
    return reg
  end
  local function input(k)
    return emit("load", k, 0)
  end
  for i = 1, 700 do
    local x, y, z = input(i % 31 + 1), input(i % 29 + 1), input(i % 7 + 1)
    local r = emit("+", x, y)
    assert(r == emit("+", y, x))
    outputs[i] = emit("-", emit("*", r, r), emit("*", z, z))
  end
  assert(#code < 2800)
  local result = 0
  for sample = 1, 9 do
    local regs, x = {}, {}
    for i = 1, 31 do
      x[i] = (sample * 41 + i * i) % 127
    end
    for pc, ins in ipairs(code) do
      local op = ins.op
      if op == "load" then
        regs[pc] = x[ins.a]
      elseif op == "+" then
        regs[pc] = regs[ins.a] + regs[ins.b]
      elseif op == "*" then
        regs[pc] = regs[ins.a] * regs[ins.b]
      else
        regs[pc] = regs[ins.a] - regs[ins.b]
      end
    end
    for i, slot in ipairs(outputs) do
      local a = x[i % 31 + 1] + x[i % 29 + 1]
      local b = x[i % 7 + 1]
      local value = regs[slot]
      assert(value == (a - b) * (a + b))
      result = result + value * i
    end
  end
  return result + #code
end

-- Backward liveness on a control-flow graph with shortcuts and back edges.
-- Recheck the fixed point and derive register conflicts from live-out sets.
function M.live_ranges()
  local n, vars = 180, 24
  local blocks, queue, queued = {}, {}, {}
  local function enqueue(i)
    if not queued[i] then
      queue[#queue + 1] = i
      queued[i] = true
    end
  end
  for i = 1, n do
    local block = { pred = {}, succ = {}, live = {}, def = i % vars + 1, use = (i * 13 + 3) % vars
      + 1 }
    blocks[i] = block
    block.live[block.use] = true
    enqueue(i)
  end
  local function edge(a, b)
    local pred, succ = blocks[b].pred, blocks[a].succ
    pred[#pred + 1] = a
    succ[#succ + 1] = b
  end
  for i = 1, n - 1 do
    edge(i, i + 1)
    if i > 15 and i % 17 == 0 then
      edge(i, i - 14)
    end
    if i % 7 == 0 and i + 5 < n then
      edge(i, i + 5)
    end
  end
  while #queue > 0 do
    local i = table.remove(queue)
    queued[i] = false
    local block = blocks[i]
    local changed = false
    for _, j in ipairs(block.succ) do
      for v in pairs(blocks[j].live) do
        if v ~= block.def and not block.live[v] then
          block.live[v] = true
          changed = true
        end
      end
    end
    if changed then
      for _, p in ipairs(block.pred) do
        enqueue(p)
      end
    end
  end
  local conflict = {}
  for v = 1, vars do
    conflict[v] = {}
  end
  local result = 0
  for i, block in ipairs(blocks) do
    for v = 1, vars do
      local live = false
      for _, j in ipairs(block.succ) do
        if blocks[j].live[v] then
          live = true
        end
      end
      assert((not not block.live[v]) == (block.use == v or (live and v ~= block.def)))
      if live and v ~= block.def then
        conflict[block.def][v] = true
        conflict[v][block.def] = true
        result = result + i * v
      end
    end
  end
  for i, row in ipairs(conflict) do
    for j in pairs(row) do
      assert(i ~= j and conflict[j][i])
      result = result + i + j
    end
  end
  return result
end

-- Allocate registers to intervals by linear scan. A full register bank causes
-- the interval ending furthest in the future to spill to a stack slot.
function M.linear_scan()
  local active, locations = {}, {}
  local available = { 1, 2, 3, 4, 5, 6, 7, 8 }
  local spilled = 0
  local function by_end(a, b)
    if a.stop == b.stop then
      return a.start < b.start
    end
    return a.stop < b.stop
  end
  local function spill(var)
    spilled = spilled + 1
    var.reg = -spilled
  end
  for start = 1, 1800 do
    local item = { start = start, stop = start + (start * 97 % 23) }
    locations[start] = item
    while active[1] and active[1].stop < start do
      available[#available + 1] = table.remove(active, 1).reg
    end
    if #available > 0 then
      item.reg = table.remove(available)
    elseif active[#active].stop > item.stop then
      local old = table.remove(active)
      item.reg = old.reg
      spill(old)
    else
      spill(item)
    end
    if item.reg > 0 then
      active[#active + 1] = item
      table.sort(active, by_end)
    end
    assert(#active + #available == 8)
  end
  local ends, sum = {}, 0
  for _, item in ipairs(locations) do
    local reg = item.reg
    assert(reg <= 8 and (ends[reg] or 0) < item.start)
    ends[reg] = item.stop
    sum = sum + (item.stop - item.start + 1) * reg
  end
  assert(spilled > 0)
  return sum
end

-- A two-pass linker resolves named imports, places sections with alignment and
-- applies PC-relative relocations in a simple word-addressed object format.
function M.link_sections()
  local modules, symbols = {}, {}
  for i = 1, 220 do
    local m = { name = "fn_" .. i, words = {}, references = {} }
    modules[i] = m
    for j = 1, i % 13 + 12 do
      m.words[j] = i * 100 + j
      if j % 3 == 1 then
        m.references[#m.references + 1] = { offset = j, target = "fn_" .. ((i * j + 47) % 220 + 1) }
      end
    end
  end
  local image = {}
  for _, m in ipairs(modules) do
    while #image % 8 ~= 0 do
      image[#image + 1] = 0
    end
    m.base = #image + 1
    assert(not symbols[m.name])
    symbols[m.name] = m.base
    for _, word in ipairs(m.words) do
      image[#image + 1] = word
    end
  end
  for _, m in ipairs(modules) do
    for _, ref in ipairs(m.references) do
      local address = m.base + ref.offset - 1
      local target = assert(symbols[ref.target])
      local delta = target - address - 1
      assert(delta >= -32768 and delta < 32768)
      image[address] = delta % 65536
    end
  end
  local sum = 0
  for i, m in ipairs(modules) do
    for j, word in ipairs(m.words) do
      local addr = m.base + j - 1
      local value = image[addr]
      if j % 3 == 1 then
        local offset = (value + 32768) % 65536 - 32768
        assert(addr + offset + 1 == modules[(i * j + 47) % 220 + 1].base)
      else
        assert(value == word)
      end
      sum = sum + addr * value
    end
  end
  return sum
end

-- Resolve forward jumps with variable-sized relative operands. Widening one
-- jump changes later addresses, so recompute until every offset fits.
function M.branch_relaxation()
  local code = {}
  for i = 1, 1500 do
    if i % 3 == 0 then
      local target = (i + ((i * 19) % 147 - 73) - 1) % 1500 + 1
      code[i] = { width = 2, target = target }
    else
      code[i] = { width = 1 + i % 4 }
    end
  end
  local pass, changed = 0, true
  while changed do
    pass = pass + 1
    assert(pass < 20)
    local addr = 0
    for _, inst in ipairs(code) do
      inst.pc = addr
      addr = addr + inst.width
    end
    changed = false
    for _, inst in ipairs(code) do
      if inst.target then
        inst.delta = code[inst.target].pc - (inst.pc + inst.width)
        if inst.width == 2 and (inst.delta < -128 or inst.delta > 127) then
          inst.width = 4
          changed = true
        end
      end
    end
  end
  local sum, wide, short = 0, 0, 0
  for _, inst in ipairs(code) do
    if inst.target then
      local bits = inst.width == 2 and 256 or 16777216
      local half = bits / 2
      local offset = (inst.delta + half) % bits - half
      assert(inst.pc + inst.width + offset == code[inst.target].pc)
      if inst.width == 2 then
        short = short + 1
      else
        wide = wide + 1
      end
      sum = sum + inst.delta * inst.width
    end
  end
  assert(wide > 0 and short > 0 and pass >= 2)
  return string.format("%d:%d:%d", sum, wide, pass)
end

-- Inlining and peephole fusion in a stack machine. Guard the rewrite with
-- structural checks and compare the two programs over the same changing input.
function M.stack_fusion()
  local code, fused = {}, {}
  local function emit(op, n)
    code[#code + 1] = { op, n }
  end
  local function expand(scale, offset)
    emit("push", scale)
    emit("mul")
    emit("push", offset)
    emit("add")
    emit("mod", 65521)
  end
  for i = 1, 60 do
    expand(i % 7 + 1, i * 53)
    if i % 4 == 0 then
      emit("push", i)
      emit("add")
    end
  end
  local i = 1
  while i <= #code do
    local a, b, c, d, e = code[i], code[i + 1], code[i + 2], code[i + 3], code[i + 4]
    if
      e
      and a[1] == "push"
      and b[1] == "mul"
      and c[1] == "push"
      and d[1] == "add"
      and e[1] == "mod"
    then
      fused[#fused + 1] = { "affine", a[2], c[2], e[2] }
      i = i + 5
    else
      fused[#fused + 1] = a
      i = i + 1
    end
  end
  local function execute(program, value)
    local stack, sp = { value }, 1
    for _, instr in ipairs(program) do
      local op = instr[1]
      if op == "push" then
        sp = sp + 1
        stack[sp] = instr[2]
      elseif op == "mul" then
        sp = sp - 1
        stack[sp] = stack[sp] * stack[sp + 1]
      elseif op == "add" then
        sp = sp - 1
        stack[sp] = stack[sp] + stack[sp + 1]
      elseif op == "mod" then
        stack[sp] = stack[sp] % instr[2]
      else
        assert(op == "affine")
        stack[sp] = (stack[sp] * instr[2] + instr[3]) % instr[4]
      end
    end
    assert(sp == 1)
    return stack[1]
  end
  local total = 0
  assert(#fused == 90)
  for seed = 1, 120 do
    local result = execute(fused, seed)
    assert(result == execute(code, seed))
    total = total + result * seed
  end
  return total
end
return M
