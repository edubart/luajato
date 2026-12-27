-- What is true in a loop or before it and no longer after it: an item or field that holds the
-- index, a length before '__len' comes, items that are no longer of one type, and products of
-- integers and floats that only fit for small ones (t2.val.stored, lenmt, len, tags, largest).
-- 'e': the turn in which it changes, 0 as long as the function gets hot
local W = {} for i = 1, 60 do W[i] = i % 2 == 0 and i or 0.5 end
local function mk (n) local t = {} for i = 1, n do t[i] = i + 0.5 end return t end
local MT = {__len = function () return 1000 end, __index = function () return 7 end}
local PM = {__pairs = function (t) return next, {5, 6, 7} end}
local fs = {
  "for i = 1, n do t[1] = i end s = s + t[1]",
  "for i = 1, n do t.x = i u.y = i end s = s + t.x + u.y",
  "local j = 0 while j < n do j = j + 1 t[j] = j * 3 end s = s + t[j] + t[1]",
  "for i = 1, n do t[2] = i u.x = i end s = s + t[2] + u.x for i = n, 1, -3 do u[2] = i up = i + 1 end s = s + t[2] + up",
  "local j = n repeat t.x = j j = j - 1 until j < 1 s = s + t.x * 100 + j",
  "for i = 1, n do s = s + #t if i == 5 then setmetatable(u, MT) end s = s + #t end setmetatable(u, nil)",
  "local v = {k} for i = 1, 9 do s = s + #v if i == 5 then setmetatable(v, MT) end end s = s + #v + (v[9] or 0)",
  "s = s + #t setmetatable(u, k == e and MT or NO) s = s + #t setmetatable(u, NO)",
  "setmetatable(u, k == e and PM or NO) for q, w in pairs(t) do s = s + 1 if q == 3 then break end end",
  "for i = n, 1, -1 do s = s + t[i] end t[k * 11 % 44 + 1] = 2.5 t[(k + 1) * 11 % 44 + 1] = k == e and k or 2.5",
  "for i = 1, n - 1, 2 do s = s + t[i] end t[k * 13 % 48 + 1] = 2.5 t[(k + 1) * 13 % 48 + 1] = k == e and k or 2.5",
  "for i = 1, n do if i > 50 then s = s + #t end end t[#t] = nil t[60 - k] = nil",
  "for i = 1, n do if t[i] == nil then s = s + #t * 100 + i break end end t[k * 7 % 50 + 1] = nil",
  "s = 9007199254740900 + k * 7 for i = 1, 5 do s = s + t.x + i end t.x = k == e and 9007199254740993 or 1",
  "for i = 1, n do W[i] = t[i] * 1021 end for i = 1, n do s = s + W[i] % 1000 end t[k * 7 % 50 + 1] = k == e and (1 << 49) + k or k % 3 == 0 and k or 0.5",
  "for i = 2, n do W[i] = t[i - 1] + 2 * t[i] + 0 end for i = 2, n do s = s + W[i] % 1000 end t[k * 7 % 50 + 1] = k == e and (1 << 53) + k or k % 3 == 0 and k or 0.5",
  "if k == e then for i = 9, 60 do t[i] = nil end end for i = 1, n do if i > 50 then s = s + #t end end for i = 8, 2, -1 do t[i] = nil end s = s * 10 + #t for i = 1, 60 do t[i] = 1.5 end",
}
for F, body in ipairs(fs) do
  local f = load("local MT, NO, PM, W = ... return function (t, u, n, e) local s, up = 0, 0 for k = 1, 40 do " .. body .. " end return s end")(MT, {}, PM, W)
  for r = 1, 60 do
    local t, u = mk(60), mk(60) t.x = 1 u.y = 1 u.x = 0
    if r > 40 and r % 2 == 0 then u = t end
    if r > 50 and r % 3 == 0 then t[r - 43] = r end
    local ok, s = pcall(f, t, u, 52, r > 40 and r % 4 * 9 or 0)
    if r > 38 then print(F, r, ok, ok and s or s:gsub("^.-:%d+: ", ""), rawlen(t)) end
  end
end
