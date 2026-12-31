-- One loop over iterators of several kinds: 'ipairs', whose state is a table, and closures,
-- whose state is nil.  What the loop has as its state is asked for in the block in which the
-- item of 'ipairs' is checked, before that
local function join(iter, t)
  local s = ''
  for k, v in iter(t) do
    local x = ''
    if type(v) == 'table' then x = tostring(k) end
    s = s .. x .. ' '
  end
  return s
end

local function ordered(keys)
  return function(t)
    local i = 0
    return function() i = i + 1; return keys[i], t[keys[i]] end
  end
end

local list, two = {'a', 'b', 'c'}, {x = {}, y = {}}
for i = 1, 6 do
  print(join(ordered{'x', 'y'}, two), join(ordered{'x'}, two), join(ipairs, list),
        join(ipairs, {{}, i, {}}))
end
