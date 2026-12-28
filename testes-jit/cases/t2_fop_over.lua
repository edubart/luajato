-- float operations whose result takes the register of their second operand, with a first
-- operand that nobody needs later, or that lives on (t2.val.fover)
local function run (l, s, p)
  local d, q, e = s, p, 0
  for i = 1, #l do
    local x = l[i]
    s = s + x.a
    p = p * x.a
    d = d - x.a
    q = q / x.a
    local s0 = s
    if x.b then s = s + x.b; p = p * x.b; d = x.b - d; q = x.b / q end
    e = e + s0 * 0.5
  end
  return s, p, d, q, e
end
local function lives (l, s)
  local e = 0.0
  for i = 1, #l do
    local x = l[i]
    local s0 = s + x.a
    s = s0
    if x.b then s = s0 - x.b; e = e + s0 end
  end
  return s, e
end
local l = {}
for i = 1, 40 do l[i] = {a = i + 0.5, b = i % 5 + 1} end
for i = 1, 40, 3 do l[i] = {c = 1, a = 0.25} end
for _ = 1, 400 do run(l, 0.5, 1.5); lives(l, 0.5) end
print(run(l, 0.5, 1.5))
print(lives(l, 0.5))
for i = 2, 40, 7 do l[i].b = i / 8 end     -- (and floats)
for _ = 1, 400 do run(l, 0.5, 1.5); lives(l, 0.5) end
print(run(l, 0.5, 1.5))
print(lives(l, 0.5))
