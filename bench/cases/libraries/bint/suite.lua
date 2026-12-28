-- train 55
local M = {}
local B = require("bint")(512)
local x = B("732019925569861497738103584091190326485774002717450142951019977472145")
function M.fibonacci()
  local a, b = B(0), B(1)
  for i = 1, 720 do
    a, b = b, a + b
  end
  return tostring(a)
end
function M.factorial()
  local a = B(1)
  for i = 2, 96 do
    a = a * i
  end
  assert(a // 96 * 96 == a)
  return tostring(a)
end
function M.binomial()
  local a = B(1)
  for k = 1, 185 do
    a = a * (371 - k) // k
  end
  return tostring(a)
end
function M.fixed_point_e()
  local term = B.ipow(10, 135)
  local e = term
  for i = 1, 128 do
    term = term // i
    e = e + term
  end
  assert(term:iszero() and tostring(e):sub(1, 16) == "2718281828459045")
  return tostring(e)
end
function M.decimal_io()
  local n = 0
  for i = 1, 48 do
    local s = tostring(x * i)
    local y = B.fromstring(s)
    assert(y == x * i)
    n = n + #s + s:byte(3)
  end
  return n
end
function M.base36()
  local y = x
  for i = 1, 40 do
    y = B.frombase(B.tobase(y, 36), 36) + i
  end
  assert(y == x + 820)
  return tostring(y)
end
function M.byte_order()
  local y = x
  for i = 1, 120 do
    local bytes = B.tobe(y)
    assert(B.fromle(bytes:reverse()) == y)
    y = B.frombe(bytes) + i
  end
  return tostring(y)
end
function M.bit_window()
  local y = B.maxinteger()
  for i = 1, 220 do
    y = (y & ~(B(255) << (i % 480))) | ((x >> i & 255) << (i % 480))
  end
  return B.tobase(y, 16)
end
function M.division()
  local total = B(0)
  for i = 1, 100 do
    local divisor = x + i
    local q, r = B.idivmod(x * x + i, divisor)
    assert(q * divisor + r == x * x + i and r < divisor)
    total = total + q + r
  end
  return tostring(total)
end
function M.powers()
  local a = B(0)
  for i = 2, 90 do
    a = a + B.ipow(i, 64)
  end
  return tostring(a)
end
function M.signed_rounding()
  local a = B(0)
  for i = 1, 128 do
    local q, r = B.tdivmod(-x, i)
    assert(q * i + r == -x and r <= 0)
    a = a + q + r
  end
  return tostring(a)
end
function M.pidigits()
  -- Unbounded spigot recurrence with bounded output and space for intermediates.
  local W = require("bint")(2048)
  local q, r, t, k, n, l = W(1), W(0), W(1), 1, 3, 3
  local digits = {}
  while #digits < 45 do
    if 4 * q + r - t < n * t then
      digits[#digits + 1] = tostring(n)
      q, r, n = 10 * q, 10 * (r - n * t), W.tointeger(10 * (3 * q + r) // t) - 10 * n
    else
      q, r, t, k, n, l =
        q * k,
        (2 * q + r) * l,
        t * l,
        k + 1,
        W.tointeger((q * (7 * k + 2) + r * l) // (t * l)),
        l + 2
    end
  end
  local pi = table.concat(digits)
  assert(pi == "314159265358979323846264338327950288419716939")
  return pi
end
return M
