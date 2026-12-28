-- random programs: loops that store values of all types into items of an array and read
-- others beside them, at distances up to 20, where each item's type goes by its place: what
-- is known of a place must not be taken for that of another
local _, R, pick, w, finish, chance = dofile((arg[0]:match(".*/") or "") .. "_gen.lua")
local consts = {"'a'", "'b'", "T", "U", "print", "true", "false", "1", "0", "2.5", "nil", "c", "i", "i + 0.5", "i > 90"}
local function dist () return chance(2) and R(41) - 21 or R(19) - 5 end
local function at (d) return d < 0 and ("[i - %d]"):format(-d) or ("[i + %d]"):format(d) end
w "local T, U, sum = {}, {}, 0"
w "local function id (v) return v == T and 5 or v == U and 6 or v == print and 7 or v end"
w "local function show (t) local s = {} for i = 1, 240 do s[i] = tostring(id(t[i])) end return table.concat(s, ' ') end"
for f = 1, 3 do
  local step, t, reads = pick{1, 7, 41, 41, 43, -1, -41}, {}, {}
  for k = 1, R(3) do reads[k] = dist() end
  local function read ()
    local x = pick{"t", "t", "t", "u"} .. at(pick(reads))
    return pick{"if X then n = n + 1 end ", "if not X then n = n + 1 end ", "if X == false then n = n + 1 end ",
      "if X == true then n = n + 1 end ", "local v = X if v then n = n + 1 end ", "if X == 'a' then n = n + 1 end ",
      "u[i] = X ", "if X == T then n = n + 1 end ", "if X == nil then n = n + 1 end ", "n = n + (tonumber(X) or 1) "}:gsub("X", x)
  end
  for _ = 1, R(2, 5) do
    t[#t + 1] = chance(2) and read() or ("t%s = %s "):format(at(chance(3) and pick(reads) or dist()), pick(consts))
  end
  if chance(2) then                  -- a tag at the offset of the stored value (8 bytes an item)
    local c = R(5) - 3
    reads[#reads + 1] = -8 * c - 3
    t[#t + 1] = ("t%s = %s "):format(at(c), pick(consts))
    t[#t + 1] = ("if t%s then n = n + 1 end "):format(at(reads[#reads]))
  else t[#t + 1] = read() end
  w(("local function f%d (t, u, c) local n = 0 for i = %s, %d do %send return n end"):format(f,
    step > 0 and "21, 210" or "210, 21", step, table.concat(t)))
  -- the types of its array: by place modulo the step, the places read of one type mostly
  w("local function new () local t = {} for i = 1, 240 do t[i] = " .. pick{"'x'", "false", "i % 5 == 1", "i"} .. " end")
  for k = 1, #reads do
    w(("for i = %d, 240, %d do t[i] = %s end"):format((20 + reads[k]) % math.abs(step) + 1, math.abs(step),
      pick{"false", "false", "i % 3 == 0", "true", "'a'", "T", "i", "i / 2"}))
  end
  w "return t end"
  w(("for k = 1, %d do local t = new() sum = (sum * 3 + f%d(t, %s, %s)) %% 1000003 if k %% 20 == 1 then print(k, sum, show(t)) end end")
    :format(pick{30, 100}, f, pick{"t", "new()"}, pick(consts):gsub("i", "k"):gsub("prknt", "print")))
end
finish()
