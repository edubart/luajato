-- What a counted loop made of its index, looked into after the loop: a quotient by 'math.floor',
-- a character and a part of a string by a comparison.  The index is one step further then
local floor, char, sub = math.floor, string.char, string.sub
local S = "abcdefghijklmnop"

local cases = {
  function() local x; for i = 1, 5 do x = i / 3 end; return floor(x) end,
  function() local x; for i = 1, 5 do x = 7 / i end; return floor(x) end,
  function(n) local x; for i = 1, 5 do x = i / n end; return floor(x) end,
  function(n) local x; for i = 1, 5 do x = n / i end; return floor(x) end,
  function() local x; for i = 5, 1, -2 do x = i / 3 end; return floor(x) end,
  function() local x; for i = 1, 5 do for j = 1, 4 do x = i / 3 end end; return floor(x) end,
  function() local s = 0; for i = 1, 5 do local x; for j = 1, 5 do x = j / 3 end
             s = s * 10 + floor(x) + floor(i / 3) end; return s end,
  function() local x; for i = 65, 69 do x = char(i) end; return x == "E" and 1 or 0 end,
  function() local x; for i = 65, 69 do x = char(i) end; return x == "F" and 1 or 0 end,
  function() local x; for i = 1, 5 do x = sub(S, i, 5) end; return x == "e" and 1 or 0 end,
  function() local x; for i = 1, 5 do x = sub(S, 4, i) end; return x == "de" and 1 or 0 end,
}

for c, f in ipairs(cases) do
  print(c, load("local f = ...; local s = 0; for k = 1, 4000 do s = s + f(k % 4 + 2) end; return s")(f))
end
