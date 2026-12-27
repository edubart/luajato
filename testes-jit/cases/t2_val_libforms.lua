-- the library functions that regions know, each with several arguments, too many of them
-- and wrong ones, where no, one, four or all results are wanted, as a condition and as a
-- tail call, with constants and with variables
local calls = {
  "math.floor(I)", "math.floor(F)", "math.floor(F, 3)", "math.floor(S)", "math.floor(-0.0)", "math.floor(N)",
  "math.ceil(F)", "math.ceil(1e300)", "math.ceil(I)", "math.max(I, F)", "math.max(I)", "math.max(I, 2, 3)",
  "math.min(F, I, 0)", "math.min(F, NAN)", "math.max(NAN, F)", "math.min(I, S)", "math.max()",
  "math.tointeger(F)", "math.tointeger(I)", "math.tointeger(2^53)", "math.tointeger(S)", "math.tointeger(T)",
  "math.ult(I, -1)", "math.ult(-1, I)", "math.ult(I, F)", "math.abs(-I)", "math.abs(math.mininteger)", "math.abs(-F)",
  "math.sqrt(I)", "math.sqrt(-1)", "math.log(8, 2)", "math.log(F, I)", "math.log(100, 10)", "math.exp(0)",
  "math.atan(1, -I)", "math.fmod(I, 2)", "math.fmod(-I, 3)", "math.fmod(F, 2)", "math.fmod(I, 0)", "math.fmod(I, 0.0)",
  "math.modf(F)", "math.modf(-F)", "math.modf(I)", "math.modf(1/0)", "math.modf(NAN)", "math.type(I)", "math.type(F)",
  "math.type(S)", "math.type()", "math.type(NIL)", "math.rad(I)", "math.deg(F)",
  "string.len(S)", "string.len(I)", "S:len()", "S:byte()", "S:byte(I)", "S:byte(-1)", "S:byte(9)", "S:byte(1, -1)",
  "S:byte(2, 3)", "S:byte(I, 1)", "S:byte(1, 100)", "string.char(I + 64)", "string.char(65, I + 65)", "string.char()",
  "string.char(256)", "string.char(-I)", "S:sub(2)", "S:sub(I, -2)", "S:sub(-2)", "S:sub(3, 2)", "S:sub(F)",
  "S:rep(3)", "S:rep(0)", "S:rep(-1)", "S:rep(2, ',')", "S:reverse()", "S:upper()", "S:lower()",
  "string.format('%d', I)", "string.format('%5.2f|%s', F, S)", "string.format('%d', F)", "string.format('%x', I)",
  "string.format('%s %s', T == nil, NIL)", "string.format('%d', S)", "string.format('x')", "string.format('%s')",
  "string.format('%g', I)", "string.format('%q', S)", "string.format('%i%%', 3.0)", "string.format('%.3s|', S)",
  "S:find('b')", "S:find('(b)(c)')", "S:find('')", "S:find('x')", "S:find('b', 3)", "S:find('.', 1, true)", "S:find('b', -9)",
  "S:match('b')", "S:match('(.)(.)')", "S:match('()b()')", "S:match('x')", "S:gsub('b', 'x')", "S:gsub('.', T)",
  "S:gsub('b', string.upper)", "S:gsub('', '-', 2)", "S:find('[')",
  "table.concat(T)", "table.concat(T, S)", "table.concat(T, ',', 2)", "table.concat(T, ',', 2, 3)", "table.concat(T, '', 5)",
  "table.concat(T, '', 1, 9)", "table.unpack(T)", "table.unpack(T, 2)", "table.unpack(T, 2, 3)", "table.unpack(T, 3, 5)",
  "table.unpack(T, 3, 2)", "table.unpack(T, I, I)", "table.unpack(S)", "table.unpack({}, 1, 2)", "table.unpack({n = 1})",
  "table.insert({}, I)", "table.insert({1, 2}, 1, I)", "table.insert({}, 5, I)", "table.insert({})", "table.insert(NIL, 1)",
  "table.remove({I, 2})", "table.remove({})", "table.remove({1, I}, 1)", "table.remove({1}, 2)", "table.remove({1}, 5)",
  "table.move({1, 2, 3}, 2, 3, 1)[1]", "table.move({1, I}, 1, 2, 3, {})[4]", "#table.move(T, 1, 3, 2, {7})",
  "tonumber(S)", "tonumber(I)", "tonumber('0x1p4')", "tonumber(' 12 ')", "tonumber('1e')", "tonumber(NIL)", "tonumber()",
  "tonumber('ff', 16)", "tonumber('8', 8)", "tonumber(I, 10)", "tonumber(T)", "tostring(I)", "tostring(F)", "tostring(NIL)",
  "tostring(true)", "tostring(S)", "tostring(-0.0)", "tostring(1e15)", "tostring(2^63)", "tostring()",
  "next({})", "next(T)", "next(T, 1)", "next(T, 3)", "next(T, 9)", "next({x = I})", "next({x = I}, 'x')", "next({}, 'x')",
  "ITER(T, 0)", "ITER(T, 2)", "ITER(T, 3)", "ITER(T, F)", "ITER(T)", "type(I)", "type(NIL)", "type()", "type(T, 1)",
  "assert(I, 2, 3)", "assert(I)", "assert(NIL, S)", "assert(false)", "assert()", "assert(NIL, I)",
  "rawlen(T)", "rawlen(S)", "rawlen(I)", "rawequal(T, T)", "rawequal(I, 1.0)", "rawget(T, 1)", "rawget(T, 9)", "rawget(T, S)",
  "rawset({}, S, I)[S]", "rawset({}, 1, I)[1]", "rawset({}, NIL, 1)", "getmetatable(S).__name", "getmetatable(I)",
  "getmetatable(T)", "getmetatable(P)", "setmetatable({}, NIL) == NIL", "setmetatable({}, I)", "setmetatable(P, {})",
  "select('#')", "select('#', NIL, NIL)", "select(2, I, F, S)", "select(-1, I, S)", "select(5, I)", "select(I, 1, 2, 3)",
}
local forms = {
  "for i = 1, n do $ s = s + 1 end return s",  -- (only for those that may stand alone)
  "for i = 1, n do local a = $ s = a end return s",
  "for i = 1, n do local a, b, c, d = $ s = show(a, b, c, d) end return s",
  "for i = 1, n do s = show($) end return s",
  "for i = 1, n do s = show(($)) end return s",
  "for i = 1, n do s = show(7, $) end return s",
  "for i = 1, n do local t = {$} s = #t .. show(t[1], t[2]) end return s",
  "for i = 1, n do if $ then s = i else s = -i end end return s",
  "local function g() return $ end for i = 1, n do s = show(g()) end return s",
  "for i = 1, n do local x, y = i, $ s = show(x, y) end return s",
}
local function show (...)
  local r = select("#", ...) .. ":"
  for i = 1, select("#", ...) do
    local v = select(i, ...)
    r = r .. (type(v) == "table" and "T" or tostring(v)) .. ","
  end
  return r
end
local env = setmetatable({show = show, NAN = 0/0, ITER = (ipairs{}),
  P = setmetatable({}, {__metatable = "own"})}, {__index = _G})
local args = {{1, 2.5, "abc", {10, 20, 30}}, {3, -7.0, "", {"x", "y", "z"}}}
local sum, count = 0, 0
for _, c in ipairs(calls) do
  local all = {}
  for k, form in ipairs(forms) do
    local f = load("local I, F, S, T, n, NIL = ... local s = 0 " .. form:gsub("%$", function () return c .. ";" end)
                   :gsub("; *([%)}])", "%1"):gsub("; then", " then"):gsub("%); s = a", ") s = a"), c, "t", env)
    if f then
      count = count + 1
      for j, a in ipairs{args[1], args[2], args[1]} do
        local ok, r
        for i = 1, 3 do ok, r = pcall(f, a[1], a[2], a[3], a[4], 12) end
        all[#all + 1] = tostring(r)
      end
    end
  end
  print(c, table.concat(all, "|"))
end
print(count)
