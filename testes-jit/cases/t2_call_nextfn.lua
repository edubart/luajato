-- threshold: 5
-- decide: compiled 6, rejected 0;
-- A CALL that finds two functions: the way for the second one is refused (its own function again,
-- too deep) and makes the call as in tier 1.  It goes by that function then, not by the first
-- one: a check for that would fail there each time
local function church ()
  local function twice (f)
    return function (x)
      return f(f(x))
    end
  end
  local f = function (x) return x + 3 end
  for i = 1, 10 do f = twice(f) end
  return f(1)
end
for i = 1, 5 do print(church()) end
