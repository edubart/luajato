-- generic loops of all kinds: each iterator with one to four variables, that the body
-- changes, with an early end, in a short and in a long loop, in a loop, inlined
local iters = {
  "pairs(t)", "next, t", "next, t, nil", "ipairs(t)", "iter, t, 0", "iter, t, 1", "next, h", "pairs(h)", "pairs(m)",
  "count(#t)", "three, t, 0", "string.gmatch('a1b2c3', '(%a)(%d)')", "object, t, 0", "pairs(own)", "ipairs(own)",
  "ipairs(t, 5)", "ipairs(e, t)", "pairs(t, t)", "ipairs((t))", "iter, t, 0.0", "iter, t, 1.5", "next, t, 2", "next, m, 'k'", "ipairs(e)", "pairs(e)", "rawget, link, 1", "coroutine.wrap(function () for i = 1, 3 do coroutine.yield(i, -i, i, 7) end end)",
}
local bodies = {
  "s = s .. show(A)", "s = s .. show(A) if #s > 90 then break end", "s = show(A) V = 5", "s = show(A) .. #s V = nil",
  "n = n + 1 if V == nil then n = n + 10 else V = n end", "local x, y = 1, 2 s = show(A) .. x + y A = y, x",
  "if n > 3 then goto on end n = n + 1 s = s .. show(A) ::on::", "local V = V s = show(V) V = {}",
}
local shapes = {
  "for A in I do B end return s .. n",
  "for j = 1, 3 do for A in I do B end end return s .. n",
  "for j = 1, 3 do s = '' for A in I do B end for A in I do B end end return s .. n",
  "local function g () for A in I do B end end for j = 1, 3 do g() end return s .. n",
}
local names = {"a", "a, b", "a, b, c", "a, b, c, d"}
local last = {"a", "b", "c", "d"}
local function show (...)
  local r = "("
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    r = r .. (type(v) == "table" and "T" or tostring(v)) .. " "
  end
  return r .. ")"
end
local own = setmetatable({5, 6}, {__pairs = function (t) return next, {9, 8, 7}, nil end,
                                  __index = function (_, i) if i < 5 then return i * 2 end end})
local env = setmetatable({show = show, iter = (ipairs{}), link = {2, 3, 4, false}, own = own, e = {}, h = {x = 1},
  m = {1, 2.5, "z", k = true}, t = {10, 20.5, "s", 40},
  count = function (n) local i = 0; return function () i = i + 1; if i <= n then return i, i * i, i end end end,
  three = function (t, i) i = i + 1; if t[i] then return i, t[i], i + 1, t[i + 1] end end,
  object = setmetatable({}, {__call = function (_, t, i) if i < 3 then return i + 1, t[i + 1], i end end})},
  {__index = _G})
local n = 0
for _, it in ipairs(iters) do
  for k, vars in ipairs(names) do
    local out = {}
    for _, shape in ipairs(shapes) do
      for _, body in ipairs(bodies) do
        local text = shape:gsub("%f[%w]B%f[%W]", (body:gsub("%%", "%%%%")))
        text = text:gsub("%f[%w]([AVI])%f[%W]", {A = vars, V = last[k], I = it})
        if k > 1 or not body:find("V = [5n]") or it:find("count") then  -- (the first one is a constant)
          local f = load("local s, n = '', 0 " .. text, "=f", "t", env)
          if f then
            n = n + 1
            local r
            for i = 1, 8 do local _ _, r = pcall(f) end
            out[#out + 1] = #r < 40 and r or #r .. r:sub(1, 20)
          end
        end
      end
    end
    print(it, vars, table.concat(out, "|"))
  end
end
print(n)
