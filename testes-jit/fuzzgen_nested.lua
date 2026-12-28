-- programs from a table: a value that may be nil, from many places, tested twice on nested ways
-- that change something or return, and what comes behind.  A program has one of 1500 parts of it
local _, R, _, w, finish = dofile((arg[0]:match(".*/") or "") .. "_gen.lua")
w("local part, of = " .. R(1500) .. ", 1500")
w [==[
collectgarbage("generational")
local src = {"local x = t.f", "local x = t[1]", "local x = c and t.f or nil", "local x if c then x = t.f end", "local x if d then x = t[1] else x = y end", "local x = up", "local x = c and n", "local x = t.g.f"}
local test = {"x", "not x", "x == nil", "x ~= nil", "x == 1", "c", "x and c", "x or d", "type(x) == 'number'", "t.f", "x == y"}
local body = {"", "x = n", "x = nil", "return x, 1", "return n", "s = x", "t.f = n", "x = t.g.f", "y = x", "break"}
local shape = {"if c then if d then if P then A end end if Q then B end else if P then A end end", "if c then if P then A else B end else if Q then B end end", "if P then A if Q then B end end", "if P then if Q then A else B end end", "if P then A elseif Q then B end", "if P then if Q then A end B end", "for i = 1, 2 do if P then A end if Q then B end end", "if P then A else if Q then B end end"}
local after = {"return x, y, s", "if x then return x, y else return y, s end", "return x == nil, s", "local z = {x, s} return z[1], z[2], y", "if x == 1 then s = x end return s, x", "for i = 1, 2 do s = x end return s"}
local acc
local function o(...) local h = acc for i = 1, select("#", ...) do local s = tostring((select(i, ...))) for j = 1, #s do h = (h * 31 + s:byte(j)) % 1000003 end end acc = (h * 3 + select("#", ...)) % 1000003 end
local c = 0
for a, S in ipairs(src) do for p, P in ipairs(test) do for q, Q in ipairs(test) do for i, A in ipairs(body) do for j, B in ipairs(body) do
  c = c + 1
  if c % of == part - 1 then
    local w = (c // of) % #shape + 1
    local code = shape[w]:gsub("%u", {P = P, Q = Q, A = A, B = B})
    do
      local run = load("local up = nil return function(t, c, d, n, y) local s = 0 " .. S .. " " .. code .. " " .. after[(c // 7) % #after + 1] .. " end, function(v) up = v end", "=code")
      if run then
        local f, set = run()
        acc = 0
        for r = 1, 260 do
          local k = r < 60 and 0 or r < 130 and r % 4 or r % 16
          set(k & 4 == 0 and 1 or nil)
          local t = {g = {f = k & 1 == 0 and 2 or nil}, f = k & 2 == 0 and 1 or (k & 8 ~= 0 and 5 or nil), k & 4 == 0 and 1 or nil}
          o(pcall(f, t, k & 1 == 0, k & 8 == 0, r % 3, k & 2 == 0 and 1 or nil))
          o(t.f)
        end
        print(c, acc, S, code)
      end
    end
  end
end end end end end]==]
finish()
