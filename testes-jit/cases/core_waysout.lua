-- threshold: 64
-- decide: candidates 6, compiled 5,
-- A function with over 2,000 ways out stays in the interpreter if each call tries them in turn,
-- also as a chain of 'elseif', but not if they are the leaves of a tree of tests.  The loop in
-- it, reached late, becomes a region only if the function is compiled.
local head = "local op, a = ... if op == 0 then for i = 1, 300 do a = a ~ i end end"

local function use(f)
  local s = 0
  for i = 1, 200 do s = s + f(i * 10, i) end
  for i = 1, 5 do s = s + f(0, i) end
  return s
end

local function tree(l, h)
  if l == h then return " return a ~ " .. l end
  local m = (l + h) // 2
  return " if op <= " .. m .. " then" .. tree(l, m) .. " else" .. tree(m + 1, h) .. " end"
end
local chain = {}
for i = 1, 2100 do chain[i] = ("if op == %d then return a - %d"):format(i, i) end

print(use(load(head .. " " .. table.concat(chain, " else") .. " end return a")))
print(use(load(head .. " " .. table.concat(chain, " end ") .. " end return a")))
print(use(load(head .. tree(1, 2100))))
