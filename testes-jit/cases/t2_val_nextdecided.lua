-- What follows a loop with a break decides the type of a value that its next turn would have.
local src = [[
local function g(R, n, q, x0, log)
  local s, z = 0, 0
  for r = 1, R do
    local x, i = x0, 0
    while true do
      if type(x) == "table" then s = s + 1 else s = s + 100 end
      log[#log + 1] = type(x)
      i = i + 1
      x = q[i * 1000]
      if i >= n then break end
    end
    z = z + (x + 1)
  end
  return s, z
end
return g]]
local function mk(n, mid, last) local q = {} ; q[7e6]=1 for i = 1, n do q[i * 1000] = {v = i} end q[(n-1)*1000] = mid; q[n * 1000] = last; q[1] = {v=5} return q end
for _, W in ipairs{1, 2, 3, 8, 40, 350} do for _, l in ipairs{7, 2.5} do
  local f = load(src)()
  f(W, 3, mk(3, {v=9}, l), {v=100}, {})
  for i = 2, 4 do for _, m in ipairs{{v=1}, 5, 5.5, "x"} do 
   local log = {}
   print(W, l, i, pcall(f, 3, i, mk(i, m, l), {v=3}, log)) print(table.concat(log," ")) end end
end end
