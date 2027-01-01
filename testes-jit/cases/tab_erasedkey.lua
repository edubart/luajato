-- An integer key whose value was erased asks __index, and a new constant key in an old table
-- keeps its value alive.
-- 1. an integer key in the hash part whose value was erased: __index counts, and the nil read is an ordinary one
local forms = {"t[k]", "t[300]", "t[k + 0]", "t[200]"}
for _, form in ipairs(forms) do local g = load("return function(t, k) local r = " .. form .. " return r end")()
  for round = 1, 3 do for _, mt in ipairs{false, {__index = function(_, k) return "idx" .. k end}, {__index = {[300] = "p300", [200] = "p200"}}, {}} do
    local t = {1, 2, [200] = "a", [300] = "b", [400] = "c"} if mt then setmetatable(t, mt) end
    local out = {} local function see() local v = g(t, 300) out[#out + 1] = tostring(v) .. (v == nil and "N" or "") .. type(v) local u = {v, v} out[#out + 1] = #u .. tostring(next(u)) .. rawlen(table.pack(v)) end
    see() t[300] = nil t[200] = nil see() see() t[300] = 7 t[200] = 8 see()
    print(form, round, table.concat(out, " ")) end end end
-- 2. a new constant key put into an old (black) table: the value must stay alive
for _, mode in ipairs{"generational", "incremental"} do
  local setters = {} for i, s in ipairs{"t.fresh = v", "t.fresh = 'x' .. v[1]", "t.fresh = function() return v end", "t.fresh = v t.again = {v}"} do setters[i] = load("return function(t, v) " .. s .. " end")() end
  for si, set in ipairs(setters) do
    for i = 1, 20 do set({a = 1}, {i}) end
    collectgarbage("incremental") collectgarbage("param", "pause", 100) collectgarbage("param", "stepsize", 4)
    local ts = {} for i = 1, 400 do local t = {a = i, b = i, c = i, d = i, e = i} t.b, t.c, t.d, t.e = nil ts[i] = t end
    collectgarbage() collectgarbage() collectgarbage(mode) local keep = {}
    if mode == "incremental" then collectgarbage("step", 1) end
    for i = 1, 400 do set(ts[i], {i}) if i % 100 == 0 then collectgarbage("step", 1) local junk = {} for j = 1, 200 do junk[j] = {j + 1000} end end end
    collectgarbage("step") local junk = {} for j = 1, 400 do junk[j] = {-j, "zz" .. j} end
    local bad = 0
    for i = 1, 400 do local v = ts[i].fresh if type(v) == "function" then v = v() end if type(v) == "table" then v = v[1] end if v ~= i and v ~= "x" .. i then bad = bad + 1 end end
    print(mode, si, "bad", bad)
  end
end
