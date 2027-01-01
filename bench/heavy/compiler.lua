-- A compiler and machine for a small language: generates source, tokenizes, parses to a tree, folds constants,
-- emits code and runs it.  SIZE is modules.  Large program, recursion, dispatch by kind, every module another source.
local SIZE = 1500
local seed = 1234
local function rnd(n) seed = (seed * 16807) % 2147483647; return seed % n + 1 end
local floor = math.floor
local function gexpr(d)
  local r = rnd(d > 0 and 9 or 3)
  if r == 1 then return tostring(rnd(99)) elseif r <= 3 then return "v" .. rnd(6)
  elseif r <= 7 then return "(" .. gexpr(d - 1) .. " " .. ({ "+", "-", "*", "%" })[rnd(4)] .. " " .. gexpr(d - 1) .. ")"
  else return gexpr(d - 1) .. " + " .. gexpr(d - 1) end
end
local function gstat(d, out, ind)
  local r = rnd(d > 0 and 6 or 3)
  if r <= 3 then out[#out + 1] = ind .. "v" .. rnd(6) .. " = " .. gexpr(3) .. ";"
  elseif r <= 5 then
    out[#out + 1] = ind .. "if " .. gexpr(1) .. " < " .. gexpr(1) .. " {"; for _ = 1, rnd(3) do gstat(d - 1, out, ind .. "  ") end
    out[#out + 1] = ind .. "} else {"; gstat(d - 1, out, ind .. "  "); out[#out + 1] = ind .. "}"
  else
    out[#out + 1] = ind .. "loop " .. rnd(6) .. " {"; for _ = 1, rnd(3) do gstat(d - 1, out, ind .. "  ") end out[#out + 1] = ind .. "}"
  end
end
local kw = { ["if"] = true, ["else"] = true, loop = true }
local function lex(s)
  local toks, n, i = {}, 0, 1
  while true do
    i = s:find("%S", i); if not i then break end
    local a, b = s:find("^%a%w*", i); local t
    if a then local w = s:sub(a, b); t = kw[w] and { k = w } or { k = "name", v = w }
    else
      a, b = s:find("^%d+", i)
      if a then t = { k = "num", v = tonumber(s:sub(a, b)) } else b = i; t = { k = s:sub(i, i) } end
    end
    n = n + 1; toks[n] = t; i = b + 1
  end
  toks[n + 1] = { k = "eof" }
  return toks
end
local P = {}; P.__index = P
function P:next() local t = self.t[self.i]; self.i = self.i + 1; return t end
function P:peek() return self.t[self.i].k end
function P:expect(k) local t = self:next(); if t.k ~= k then error("expected " .. k .. " got " .. t.k) end return t end
local prec = { ["+"] = 1, ["-"] = 1, ["*"] = 2, ["%"] = 2 }
function P:primary()
  local t = self:next()
  if t.k == "num" then return { op = "num", v = t.v } elseif t.k == "name" then return { op = "var", v = t.v }
  elseif t.k == "(" then local e = self:expr(0); self:expect(")"); return e end
  error("bad token " .. t.k)
end
function P:expr(min)
  local l = self:primary()
  while true do
    local p = prec[self:peek()]
    if not p or p <= min then return l end
    local op = self:next().k; l = { op = op, a = l, b = self:expr(p) }
  end
end
function P:block() self:expect("{"); local b = {}; while self:peek() ~= "}" do b[#b + 1] = self:stat() end self:next(); return b end
function P:stat()
  local t = self:next()
  if t.k == "name" then self:expect("="); local e = self:expr(0); self:expect(";"); return { op = "set", v = t.v, e = e }
  elseif t.k == "if" then
    local a = self:expr(0); self:expect("<"); local b = self:expr(0); local yes = self:block(); local no = {}
    if self:peek() == "else" then self:next(); no = self:block() end
    return { op = "if", a = a, b = b, yes = yes, no = no }
  elseif t.k == "loop" then local n = self:expect("num").v; return { op = "loop", n = n, body = self:block() } end
  error("bad statement " .. t.k)
end
local folded = 0
local function fold(e)
  if e.a then
    e.a, e.b = fold(e.a), fold(e.b)
    if e.a.op == "num" and e.b.op == "num" then
      local a, b, v = e.a.v, e.b.v
      if e.op == "+" then v = a + b elseif e.op == "-" then v = a - b elseif e.op == "*" then v = a * b % 65536 elseif b ~= 0 then v = a % b end
      if v then folded = folded + 1; return { op = "num", v = v } end
    end
  end
  return e
end
local emit = {}
local function gen(c, n) return emit[n.op](c, n) end
local function put(c, op, x) local n = c.n + 1; c.n = n; c.op[n] = op; c.x[n] = x or 0; return n end
emit.num = function(c, n) put(c, "push", n.v) end
emit.var = function(c, n) put(c, "get", c.slot[n.v] or 1) end
for _, op in ipairs({ "+", "-", "*", "%" }) do emit[op] = function(c, n) gen(c, n.a); gen(c, n.b); put(c, op) end end
emit.set = function(c, n) gen(c, fold(n.e)); put(c, "set", c.slot[n.v]) end
emit["if"] = function(c, n)
  gen(c, fold(n.a)); gen(c, fold(n.b)); local j = put(c, "jge")
  for i = 1, #n.yes do gen(c, n.yes[i]) end local k = put(c, "jmp"); c.x[j] = c.n + 1
  for i = 1, #n.no do gen(c, n.no[i]) end c.x[k] = c.n + 1
end
emit.loop = function(c, n)
  c.depth = c.depth + 1; local s = 6 + c.depth
  put(c, "push", n.n); put(c, "set", s); local top = c.n + 1
  for i = 1, #n.body do gen(c, n.body[i]) end
  put(c, "dec", s); put(c, "jpos", top); c.depth = c.depth - 1
end
local function run(c, r)
  local op, x, st, sp, pc, steps = c.op, c.x, {}, 0, 1, 0
  while pc <= c.n do
    local o, a = op[pc], x[pc]; pc = pc + 1; steps = steps + 1
    if o == "get" then sp = sp + 1; st[sp] = r[a]
    elseif o == "push" then sp = sp + 1; st[sp] = a
    elseif o == "set" then r[a] = st[sp]; sp = sp - 1
    elseif o == "+" then sp = sp - 1; st[sp] = (st[sp] + st[sp + 1]) % 65536
    elseif o == "-" then sp = sp - 1; st[sp] = (st[sp] - st[sp + 1]) % 65536
    elseif o == "*" then sp = sp - 1; st[sp] = st[sp] * st[sp + 1] % 65536
    elseif o == "%" then sp = sp - 1; local d = st[sp + 1]; st[sp] = d ~= 0 and st[sp] % d or 0
    elseif o == "jge" then sp = sp - 2; if st[sp + 1] >= st[sp + 2] then pc = a end
    elseif o == "jmp" then pc = a
    elseif o == "dec" then r[a] = r[a] - 1; sp = sp + 1; st[sp] = r[a]
    elseif o == "jpos" then sp = sp - 1; if st[sp + 1] > 0 then pc = a end end
  end
  return steps
end
local steps, size, sum, keep = 0, 0, 0, {}
for m = 1, SIZE do
  local out = {}; for i = 1, 60 do gstat(3, out, "") end
  local toks = lex(table.concat(out, "\n")); local p = setmetatable({ t = toks, i = 1 }, P); local tree = {}
  while p:peek() ~= "eof" do tree[#tree + 1] = p:stat() end
  local c = { op = {}, x = {}, n = 0, depth = 0, slot = { v1 = 1, v2 = 2, v3 = 3, v4 = 4, v5 = 5, v6 = 6 } }
  for i = 1, #tree do gen(c, tree[i]) end
  local r = { 1, 2, 3, 4, 5, 6 }; for i = 7, 20 do r[i] = 0 end
  for k = 1, 3 do steps = steps + run(c, r) end
  size = size + c.n; for i = 1, 6 do sum = (sum + r[i]) % 1000003 end
  keep[m % 40 + 1] = { tree, c }
end
local answer = table.concat({ steps, size, folded, floor(sum) }, " ")
assert(answer == "18825506 3875488 80869 694864", answer)
