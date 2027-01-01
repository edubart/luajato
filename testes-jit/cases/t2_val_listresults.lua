-- the iterator of 'ipairs' called by the program, with all its results: two, or one nil at the
-- end.  How many there are depends on the type of the item, which is a guess until then.
-- (Forced failures, which only the check build knows, change such guesses)
if not arg[1] then
  for _, env in ipairs{"LUA_JIT_THRESHOLD=0 LUA_JIT_FORCE=529", "LUA_JIT_THRESHOLD=30 LUA_JIT_FORCE=39"} do
    local p = io.popen(env .. " '" .. arg[-1] .. "' '" .. arg[0] .. "' run")
    io.write(p:read("a")); p:close()
  end
end

local function all(f, ...)
  local iter, state, control = ...
  while true do
    local v = table.pack(iter(state, control))
    control = v[1]
    if control == nil then return true end
    if not f(table.unpack(v, 1, v.n)) then return false end
  end
end

local function some(_, x) return x ~= nil end

local bad = 0
for i = 1, 200 do
  if not all(some, ipairs{}) then bad = bad + 1 end
  if not all(some, ipairs{1.5, 2.5, 3.5}) then bad = bad + 1 end
end
print(bad)

-- 'table.remove': what it leaves in the item's place depends on that type, too
local function take(list)
  local n = 0
  while #list > 0 do
    local v = table.remove(list)
    if list[#list + 1] ~= nil then return -1 end
    n = n + #tostring(v)
  end
  return n
end

for i = 1, 60 do
  local n = take{1.5, 2.5, 3.5} + take{"a", i, "bc"} + take{true, false}
  if i % 20 == 0 then print(n) end
end
