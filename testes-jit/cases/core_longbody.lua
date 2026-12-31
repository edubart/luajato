-- threshold: 64
-- decide: candidates 9, compiled 8,
-- A loop or function of more than 8,000 instructions (LUAJ_MAXBODY) that runs more than an
-- eighth of so many each time stays in the interpreter, but not a small loop in it, nor one
-- that passes over most of its body or leaves early.  One with over 2,000 ways out stays, too.
local body = ("a = (a ~ i) + 1 "):rep(3500)

local loop = load("local n = ... local a = 0 for i = 1, n do " .. body .. " end return a")
print(loop(100))

local tests = load("local n = ... local a, o = 0, {k = 1} for i = 1, n do " ..
  ("if (o.k or 2) == i then a = a + 1 end "):rep(1500) .. " end return a")
print(tests(100))

local func = load("local i = ... local a = 0 " .. body .. " return a")
local s = 0
for i = 1, 40 do s = s + func(i) + func(-i) end
print(s)

local both = load([[local n = ... local a = 0
  for i = 1, n do
    ]] .. body .. [[
    for j = 1, 2000 do a = a + (j & i) end
  end
  return a]])
print(both(20))

local branches = {}
for i = 1, 1500 do
  branches[i] = ("if op == %d then a = a + %d; a = a ~ i; a = a & 0xffff"):format(i, i)
end
local dispatch = load("local n = ... local a = 0 for i = 1, n do local op = i % 7 + 1 " ..
                      table.concat(branches, " else") .. " end end return a")
print(dispatch(1000))

-- 1,500 instructions of over 8,000 each turn
local part = load("local n = ... local a = 0 for i = 1, n do " .. body:sub(1, #body // 7) ..
                  " if i < 0 then " .. body .. " end end return a")
print(part(1000))

local early = load("local i = ... if i & 1 == 0 then return i end local a = 0 " .. body ..
                   " return a")
local leaves = load("local n = ... local a = 0 while true do n = n - 1 " ..
                    "if n < 0 then break end " .. body:gsub("i", "n") .. " end return a")
for i = 1, 1000 do s = s + (i % 8 == 1 and early(i) or early(2 * i)) end
print(s, leaves(700))

-- 2,100 ways out: the interpreter tries them faster
local outs = {}
for i = 1, 2100 do outs[i] = ("if op == %d then return a + %d end"):format(i, i) end
outs = load("local op, a = ... " .. table.concat(outs, " "))
for i = 1, 200 do s = s + (outs(i * 11, i) or 0) end
print(s)
