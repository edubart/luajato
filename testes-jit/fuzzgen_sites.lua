-- programs from a table: one call that meets two functions, which one is first and later both
-- in turns, all pairs of them in many forms of call.  A program has one of 400 parts of the table
local _, R, _, w, finish = dofile((arg[0]:match(".*/") or "") .. "_gen.lua")
w("local part, of = " .. R(400) .. ", 400")
w [==[
collectgarbage("generational")
local function rec(t, n) if n and n > 5 then return t[1], n end return rec(t, (n or 0) + 1) end
local up = 0
local F = {
  {"unpack", table.unpack}, {"rec", rec}, {"one", function(t) return t[1] end}, {"two", function(t) return t[2], t[1] end},
  {"none", function() end}, {"va", function(...) return ... end}, {"tail", function(t) return table.unpack(t) end},
  {"loop", function(t) local s = 0 for i = 1, #t do s = s + (tonumber(t[i]) or 0) end return s, #t end},
  {"up", function(t) up = up + 1 return up, t.x end}, {"self", function(t) return t end},
  {"concat", function(t) return #t .. "", t.x end}, {"next", next}, {"pairs", pairs}, {"ipairs", ipairs}, {"rawlen", rawlen},
  {"select", function(t) return select(2, t[1], t[2], t[3]) end}, {"type", type}, {"getmt", getmetatable}, {"tostr", function(t) return tostring(t[1]) end},
  {"pcall", function(t) return pcall(rec, t) end}, {"insert", function(t) t[#t + 1] = nil return #t end},
  {"obj", setmetatable({}, {__call = function(_, t) return t[1], t.x end})}, {"clos", (function() local c = 1 return function(t) c = c + 1 return c, t[3] end end)()},
  {"pack", table.pack}, {"wrap", coroutine.wrap(function(t) while true do t = coroutine.yield(t[1], "co") end end)},
  {"remove", function(t) local v = table.remove(t) if v then t[#t + 1] = v end return v end},
}
local forms = {
  "local u = {f(t)} o(#u, u[1], u[2], u[3], u[4])", "local u = {n, f(t)} o(#u, u[1], u[2], u[3])", "local u = {f(t), n} o(#u, u[1], u[2])",
  "local a = f(t) o(a)", "local a, b = f(t) o(a, b)", "local a, b, c, d = f(t) o(a, b, c, d)", "f(t) o(n)", "o(f(t))", "o(n, f(t))", "o(select('#', f(t)))",
  "local u = {x = f(t)} o(u.x)", "local u = {} u[1], u[2] = f(t) o(u[1], u[2])", "if f(t) then s = s + 1 end o(s)", "local a = f(t) == t[1] o(a)",
  "local a = not f(t) or n o(a)", "for i = 1, 2 do local a, b = f(t) o(a, b) end", "local u = {{f(t)}, {f(t)}} o(#u[1], u[1][1], u[2][2])", "local u = {f(t)} if #u > 1 then u = {f(u)} end o(#u, u[1])",
  "o(pcall(f, t))", "local a = (f(t)) o(a)", "local k = 0 for a, b in it(f, t) do k = k + 1 o(a, b) if k > 3 then break end end", "return f(t)", "return n, f(t)", "o(id(f(t)))", "o(id(id(f(t))))",
  "local u = {table.unpack{f(t)}} o(#u, u[1])", "local g = f o(g(t)) if n == 2 then g = id end o(g(t))",
}
local function it(f, t) if f == pairs or f == ipairs or f == next then return pairs(t) end return ipairs({f(t)}) end
local function id(...) return ... end
local acc
local function show(v) local ty = type(v) if ty == "table" then return "T" .. #v elseif ty == "function" then return "F" end return tostring(v) end
local function o(...) local h = acc for i = 1, select("#", ...) do local s = show((select(i, ...))) h = (h * 31 + #s * 7 + s:byte(-1)) % 1000003 end acc = (h * 3 + select("#", ...)) % 1000003 end
local lists = {{5, 6, 7, x = 1}, {5, 6, 7, x = 2}, {1, 6}, {"a", 2.5, {}, true, x = false}, {}, {1, 2, 3, 4, 5, 6, 7, 8, 9, x = 4}}
local c = 0
for i, form in ipairs(forms) do
  for a = 1, #F do for b = 1, #F do
    c = c + 1
    if a ~= b and c % of == part - 1 then
      local run = load("local o, id, it = ... return function(f, t, n) local s = 0 " .. form .. (form:find "^return" and "" or " for i = 1, n do s = s + i end return s") .. " end", "=form")(o, id, it)
      acc = 0 up = 0
      for v = 1, 2 do
        local from = v == 1 and 260 or 400
        for r = 1, 700 do
          local g = r > 200 and r % 3 == 0 and F[b][2] or F[a][2]
          local ok, x, y, z = pcall(run, g, lists[r > from and r % #lists + 1 or r % 2 + 1], r % 5)
          if not ok then x = 0 end
          o(ok, x, y, z)
        end
      end
      print(i, F[a][1], F[b][1], acc)
    end
  end end
end]==]
finish()
