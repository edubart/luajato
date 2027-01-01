-- Text: makes JSON lines, parses them with a hand-written parser, transforms, counts words, writes JSON again.
-- SIZE is thousands of lines.  Strings, patterns, small tables that die, a dictionary that grows.
local SIZE = 130
local seed = 99
local function rnd(n) seed = (seed * 16807) % 2147483647; return seed % n + 1 end
local syl = { "ka", "ro", "mi", "ten", "sol", "ve", "lu", "dar", "ne", "pi", "gor", "sha" }
local function word() local s = syl[rnd(12)] .. syl[rnd(12)]; if rnd(3) == 1 then s = s .. syl[rnd(12)] end return s end
local sub, byte, find, format, concat, gsub = string.sub, string.byte, string.find, string.format, table.concat, string.gsub
local esc = { ['"'] = '\\"', ["\\"] = "\\\\", ["\n"] = "\\n" }
local function encode(v, out)
  local t = type(v)
  if t == "string" then out[#out + 1] = '"' .. gsub(v, '["\\\n]', esc) .. '"'
  elseif t == "number" then out[#out + 1] = format("%.10g", v)
  elseif t == "table" then
    if v[1] ~= nil then
      out[#out + 1] = "["; for i = 1, #v do if i > 1 then out[#out + 1] = "," end encode(v[i], out) end out[#out + 1] = "]"
    else
      local ks = {}; for k in pairs(v) do ks[#ks + 1] = k end table.sort(ks)
      out[#out + 1] = "{"
      for i = 1, #ks do if i > 1 then out[#out + 1] = "," end out[#out + 1] = '"' .. ks[i] .. '":'; encode(v[ks[i]], out) end
      out[#out + 1] = "}"
    end
  else out[#out + 1] = tostring(v) end
end
local unesc = { n = "\n", ['"'] = '"', ["\\"] = "\\" }
local decode
local function skip(s, i) local _, e = find(s, "^[ \t\r\n]*", i); return e + 1 end
local function str(s, i)
  local j, parts = i + 1, nil
  while true do
    local k = find(s, '["\\]', j)
    if byte(s, k) == 34 then
      if not parts then return sub(s, i + 1, k - 1), k + 1 end
      parts[#parts + 1] = sub(s, j, k - 1); return concat(parts), k + 1
    end
    parts = parts or { }; parts[#parts + 1] = sub(s, #parts == 0 and i + 1 or j, k - 1)
    parts[#parts + 1] = unesc[sub(s, k + 1, k + 1)]; j = k + 2
  end
end
function decode(s, i)
  i = skip(s, i); local c = byte(s, i)
  if c == 34 then return str(s, i)
  elseif c == 123 then
    local t = {}; i = skip(s, i + 1)
    if byte(s, i) == 125 then return t, i + 1 end
    while true do
      local k, v; k, i = str(s, i); i = skip(s, i) + 1; v, i = decode(s, i); t[k] = v; i = skip(s, i)
      if byte(s, i) == 125 then return t, i + 1 end
      i = skip(s, i + 1)
    end
  elseif c == 91 then
    local t, n = {}, 0; i = skip(s, i + 1)
    if byte(s, i) == 93 then return t, i + 1 end
    while true do n = n + 1; t[n], i = decode(s, i); i = skip(s, i); if byte(s, i) == 93 then return t, i + 1 end i = i + 1 end
  elseif c == 116 then return true, i + 4 elseif c == 102 then return false, i + 5 elseif c == 110 then return nil, i + 4
  else local a, b = find(s, "^-?%d+%.?%d*[eE]?[+-]?%d*", i); return tonumber(sub(s, a, b)), b + 1 end
end
local lines = {}
for i = 1, SIZE * 1000 do
  local ws = {}; for k = 1, 4 + rnd(8) do ws[k] = word() end
  local out = {}
  encode({ id = i, title = concat(ws, " "), price = rnd(100000) / 100, tags = { word(), word() }, ok = rnd(2) == 1,
    note = rnd(5) == 1 and 'say "' .. word() .. '"\nend' or "", pos = { x = rnd(100), y = rnd(100) } }, out)
  lines[i] = concat(out)
end
local count, total, bytes, longest = {}, 0, 0, 0
local distinct = 0
for pass = 1, 2 do
  for i = 1, #lines do
    local r = decode(lines[i], 1)
    for w in r.title:gmatch("%a+") do local c = count[w]; if not c then distinct = distinct + 1; c = 0 end count[w] = c + 1 end
    if r.ok then total = total + r.price end
    r.title = r.title:gsub("^%l", string.upper); r.slug = r.title:lower():gsub("[^%w]+", "-"); r.pos.x = r.pos.x + r.pos.y
    if #r.note > 0 then r.note = r.note:rep(2, "|") end
    local out = {}; encode(r, out); local s = concat(out); bytes = bytes + #s
    if pass == 1 then lines[i] = s end
    if #s > longest then longest = #s end
  end
end
local ks = {}; for k in pairs(count) do ks[#ks + 1] = k end
table.sort(ks, function(a, b) if count[a] ~= count[b] then return count[a] > count[b] end return a < b end)
local answer = table.concat({ distinct, ks[1], count[ks[1]], format("%.2f", total), bytes, longest }, " ")
assert(answer == "3744 nepi 10024 64925353.06 62367882 392", answer)
