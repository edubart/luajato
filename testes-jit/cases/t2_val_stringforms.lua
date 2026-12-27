-- parts and bytes of strings of several lengths, at constant and changing places inside
-- and outside of the string, for a value, a comparison, or as a table's key
local calls = {
  "s:byte(P)", "s:byte(P, Q)", "s:sub(P)", "s:sub(P, Q)", "s:sub(P, Q):byte()", "s:sub(P, Q):byte(2)", "s:sub(P):byte(-1)", "#s:sub(P, Q)",
  "s:sub(P, P)", "s:sub(P, Q):upper()", "s:sub(P, Q):sub(2, 2)", "(s:sub(P, Q) .. 'x'):byte(Q)", "s:rep(P)", "s:find('b', P, true)", "s:find('b', P)",
  "s:sub(P, Q):rep(2)", "string.char(s:byte(P) or 65)", "s:sub(P, Q):find('c')", "tostring(s:sub(P, Q))", "tonumber(s:sub(P, Q), 16)",
}
local places = {"1", "0", "2", "-1", "-3", "4", "i", "i + 1", "i - 3", "-i", "#s", "#s - i", "2.0", "100", "math.mininteger", "math.maxinteger", "k"}
local uses = {
  "r = r .. show(C)", "local a, b = C r = r .. show(b) .. show(a)", "if C == 'b' or C == 98 then n = n + i end", "local v = C if v then t[v] = i n = n + (t.b or 1) end",
  "old = C if i == 4 then last = old end", "if C == s:sub(i, i) then n = n + 1 end",
}
local function show (v) return tostring(v) .. "," end
local env = setmetatable({show = show}, {__index = _G})
local strings = {"abc", "", "b", "fabcabcabcdef0123456789", "12", "\0b\255"}
local count, sum = 0, 0
local function add (r) for i = 1, #r do sum = (sum * 31 + r:byte(i)) & 0xffffffffffff end end
for a, call in ipairs(calls) do
  for b, p in ipairs(places) do
    for c, q in ipairs(places) do
      local two = call:find("Q")
      if two and (a + b + c) % 2 == 0 or not two and c <= #uses then
        local text = call:gsub("%f[%w]P%f[%W]", p):gsub("%f[%w]Q%f[%W]", q)
        local use = uses[(two and a + b * 2 + c * 3 or c) % #uses + 1]
        local f = assert(load("local s, k = ... local r, n, t, old, last = '', 0, {} for i = 1, 5 do " .. use:gsub("%f[%w]C%f[%W]", function () return text end) ..
                              " end return r .. n .. show(old) .. show(last)", "=f", "t", env))
        for d = 0, 3 do
          local s = strings[(a + b + c + d // 2) % #strings + 1]
          if not (call:find("rep") and p:find("max")) then
            local ok, r = pcall(f, s, 3)
            count = count + 1
            add(ok and r or (r:gsub("%(.*%)", "")))
          end
        end
      end
    end
  end
  print(call, count, sum)
end
