-- holdout
-- train: ackermann tak
local M = {}
-- Small independent adaptations of cross-language and VM workloads.
function M.ackermann()
  local function ack(m, n)
    if m == 0 then
      return n + 1
    end
    if n == 0 then
      return ack(m - 1, 1)
    end
    return ack(m - 1, ack(m, n - 1))
  end
  local x = ack(3, 6)
  assert(x == 509)
  return x
end
function M.tak()
  local function tak(x, y, z)
    if y >= x then
      return z
    end
    return tak(tak(x - 1, y, z), tak(y - 1, z, x), tak(z - 1, x, y))
  end
  return tak(18, 12, 6)
end
function M.collatz()
  local lens = { [1] = 1 }
  local function len(x)
    if lens[x] then
      return lens[x]
    end
    local n = 1 + len(x % 2 == 0 and x / 2 or 3 * x + 1)
    lens[x] = n
    return n
  end
  local max, best = 0, 0
  for i = 1, 10000 do
    local n = len(i)
    if n > max then
      max, best = n, i
    end
  end
  assert(best == 6171)
  return best .. ":" .. max
end
function M.nqueens()
  local cols, left, right = {}, {}, {}
  local function place(r)
    if r == 10 then
      return 1
    end
    local n = 0
    for c = 1, 9 do
      local a, b = r - c, r + c
      if not (cols[c] or left[a] or right[b]) then
        cols[c], left[a], right[b] = true, true, true
        n = n + place(r + 1)
        cols[c], left[a], right[b] = false, false, false
      end
    end
    return n
  end
  local n = place(1)
  assert(n == 352)
  return n
end
function M.binary_search_tree()
  local root = {}
  for i = 1, 3000 do
    local k = i * 181 % 3011
    local node = root
    while node.k do
      node = node[k < node.k and 1 or 2]
    end
    node.k = k
    node[1] = {}
    node[2] = {}
  end
  local function walk(node, d)
    if not node.k then
      return 0
    end
    return walk(node[1], d + 1) + node.k * d + walk(node[2], d + 1)
  end
  return walk(root, 1)
end
function M.splay()
  local function splay(t, k)
    local dummy = {}
    local l, r = dummy, dummy
    while true do
      if k < t.key then
        if not t.left then
          break
        end
        if k < t.left.key then
          local y = t.left
          t.left = y.right
          y.right = t
          t = y
          if not t.left then
            break
          end
        end
        r.left = t
        r = t
        t = t.left
      elseif k > t.key then
        if not t.right then
          break
        end
        if k > t.right.key then
          local y = t.right
          t.right = y.left
          y.left = t
          t = y
          if not t.right then
            break
          end
        end
        l.right = t
        l = t
        t = t.right
      else
        break
      end
    end
    l.right = t.left
    r.left = t.right
    t.left = dummy.right
    t.right = dummy.left
    return t
  end
  local t = { key = 1 }
  for i = 2, 1000 do
    t = { key = i, left = t }
  end
  local s = 0
  for i = 1, 4000 do
    local k = i * 317 % 1000 + 1
    t = splay(t, k)
    assert(t.key == k)
    s = s + (t.left and t.left.key or 0)
  end
  return s
end
function M.brainfuck()
  local src = "++++++++++[>++++++++++[>+++<-]<-]>>."
  local jump, stack = {}, {}
  for i = 1, #src do
    local op = src:sub(i, i)
    if op == "[" then
      stack[#stack + 1] = i
    elseif op == "]" then
      local j = table.remove(stack)
      jump[i] = j
      jump[j] = i
    end
  end
  local s = 0
  for j = 1, 100 do
    local p, pc, a = 1, 1, { 0, 0, 0 }
    while pc <= #src do
      local op = src:byte(pc)
      if op == 43 then
        a[p] = (a[p] + 1) % 256
      elseif op == 45 then
        a[p] = a[p] - 1
      elseif op == 62 then
        p = p + 1
      elseif op == 60 then
        p = p - 1
      elseif op == 46 then
        s = s + a[p]
      elseif (op == 91) == (a[p] == 0) then
        pc = jump[pc]
      end
      pc = pc + 1
    end
  end
  assert(s == 4400)
  return s
end
function M.base64()
  local chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
  local function encode(s)
    local a = {}
    for i = 1, #s, 3 do
      local x, y, z = s:byte(i, i + 2)
      local v = x * 65536 + (y or 0) * 256 + (z or 0)
      for k = 3, 0, -1 do
        local j = math.floor(v / 64 ^ k) % 64 + 1
        a[#a + 1] = (k == 0 and not z or k == 1 and not y) and "=" or chars:sub(j, j)
      end
    end
    return table.concat(a)
  end
  assert(encode("foobar") == "Zm9vYmFy")
  local out = encode(("test123"):rep(1000))
  return #out .. out:sub(-8)
end
function M.life()
  local w = 48
  local a, b = {}, {}
  for i = 0, w * w - 1 do
    a[i] = (i * i % 73) < 24 and 1 or 0
  end
  for gen = 1, 25 do
    for i = 0, w * w - 1 do
      local n = 0
      for dy = -1, 1 do
        for dx = -1, 1 do
          n = n + a[(i + dy * w + dx) % (w * w)]
        end
      end
      b[i] = (n == 3 or n == 4 and a[i] == 1) and 1 or 0
    end
    a, b = b, a
  end
  local s = 0
  for i = 0, w * w - 1 do
    s = s + i * a[i]
  end
  return s
end
function M.pancake_sort()
  local a = {}
  for i = 1, 400 do
    a[i] = i * 109 % 401
  end
  local function flip(n)
    for j = 1, math.floor(n / 2) do
      a[j], a[n - j + 1] = a[n - j + 1], a[j]
    end
  end
  local s = 0
  for n = 400, 2, -1 do
    local k = 1
    for j = 2, n do
      if a[j] > a[k] then
        k = j
      end
    end
    if k ~= n then
      flip(k)
      flip(n)
      s = s + k + n
    end
    assert(a[n] == n)
  end
  return s
end
function M.chameneos()
  local a = { 0, 1, 2, 1, 0, 2, 1, 2, 0, 1 }
  local hist = { 0, 0, 0 }
  for i = 1, 30000 do
    local x, y = i * 7 % 10 + 1, (i * 3 + 1) % 10 + 1
    local z = (-a[x] - a[y]) % 3
    a[x], a[y] = z, z
    hist[z + 1] = hist[z + 1] + 1
  end
  return table.concat(hist, ",")
end
function M.coroutine_sieve()
  local function numbers()
    for i = 2, 500 do
      coroutine.yield(i)
    end
  end
  local function filter(stream, p)
    return coroutine.wrap(function()
      for v in stream do
        if v % p ~= 0 then
          coroutine.yield(v)
        end
      end
    end)
  end
  local src = coroutine.wrap(numbers)
  local count = 0
  while true do
    local v = src()
    if not v then
      break
    end
    count = count + 1
    src = filter(src, v)
  end
  assert(count == 95)
  return count
end
function M.histogram()
  local t = {}
  for i = 1, 50000 do
    local k = math.floor(i * 91 % 4093 / 16)
    t[k] = (t[k] or 0) + 1
  end
  local s = 0
  for k, v in pairs(t) do
    s = s + k * v * v
  end
  return s
end
function M.word_frequency()
  local s = ("The quick brown fox jumps over the lazy dog. A fox!\n"):rep(800)
  local t = {}
  for w in s:lower():gmatch("%a+") do
    t[w] = (t[w] or 0) + 1
  end
  return t.the * 3 + t.fox + t.dog
end
return M
