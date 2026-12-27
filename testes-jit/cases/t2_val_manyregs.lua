-- tier 2 in functions with many registers: the sets of a frame's slots have 128 bits, and
-- regions refuse a frame of more than 120.  For counts around 64 and that limit: loops with
-- values, tables and an inlined call in the last registers, two ways that meet, a check that
-- fails late, and an upvalue.
-- decide: rejected 18;
-- (a slot from the 128th on is out of reach there: fewer regions)
-- decide riscv64: rejected 12;
local function make (n)
  local names, vals, uses = {}, {}, {}
  for i = 1, n do names[i] = "v" .. i; vals[i] = i % 7 end
  for i = n, 1, -13 do uses[#uses + 1] = "s = s + v" .. i .. "; v" .. i .. " = v" .. i .. " + 1" end
  return load("local function add (x, y) local z = {x, k = y}; if x > y then return z.k, x end return x, z.k end\n"
    .. "return function (t, m)\nlocal " .. table.concat(names, ", ") .. " = " .. table.concat(vals, ", ") .. [[

    local s, up = 0, 0
    local function get () return up end
    for i = 1, m do
      local p, q, o = i, i + 1, {i, x = s}
      if i % 3 == 0 then p, q = q, p; o.x = o.x + 1 else s = s + 1 end
      local a, b = add(p, q % 5)
      s = o.x + a * 3 + b + (t[i] or 0) + #t
      up = up + p
      ]] .. table.concat(uses, "; ") .. "\n    end\n    return s, get(), v" .. n .. ", v1\n  end")()
end
local t = {}
for i = 1, 40 do t[i] = i end
for _, n in ipairs {30, 46, 47, 48, 50, 51, 52, 56, 60, 100, 108, 110, 111, 112, 113, 114, 116, 120, 180} do
  local f = make(n)
  t[33] = 33
  for _ = 1, 60 do f(t, 40) end
  print(n, f(t, 40))
  t[33] = 0.5
  print(n, f(t, 45))
  t[33] = "7"
  print(n, f(t, 45))
end
