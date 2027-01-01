-- An in-memory database of records with indexes: load, query mixes that change, updates, deletions, reports.
-- SIZE is thousands of records.  Large heap (about 300 bytes a record), string keys, sorting, closures.
local SIZE = 500
local seed = 42
local function rnd(n) seed = (seed * 16807) % 2147483647; return seed % n + 1 end
local cities = { "lisbon", "osaka", "quito", "oslo", "accra", "lima", "turin", "hanoi", "perth", "leeds" }
local plans = { "free", "basic", "pro", "team" }
local Store = {}; Store.__index = Store
function Store.new() return setmetatable({ rows = {}, byemail = {}, bycity = {}, n = 0, alive = 0, log = {} }, Store) end
function Store:insert(r)
  self.n = self.n + 1; r.id = self.n; self.rows[r.id] = r; self.byemail[r.email] = r
  local c = self.bycity[r.city]; if not c then c = {}; self.bycity[r.city] = c end
  c[#c + 1] = r; self.alive = self.alive + 1
  return r
end
function Store:remove(id)
  local r = self.rows[id]; if not r then return false end
  self.rows[id] = nil; self.byemail[r.email] = nil; r.dead = true; self.alive = self.alive - 1
  return true
end
function Store:find(email) return self.byemail[email] end
function Store:select(city, pred)
  local out, c = {}, self.bycity[city]
  for i = 1, #c do local r = c[i]; if not r.dead and pred(r) then out[#out + 1] = r end end
  return out
end
function Store:compact()
  for city, c in pairs(self.bycity) do
    local d, k = {}, 0
    for i = 1, #c do if not c[i].dead then k = k + 1; d[k] = c[i] end end
    self.bycity[city] = d
  end
end
local db = Store.new()
for i = 1, SIZE * 1000 do
  db:insert({ email = "user" .. i .. "@mail" .. (i % 97) .. ".org", city = cities[rnd(#cities)], plan = plans[rnd(4)],
    age = 17 + rnd(60), balance = rnd(100000) / 100, visits = 0, tags = { rnd(50), rnd(50) } })
end
local sum, hits = 0, 0
for round = 1, 12 do
  for q = 1, SIZE * 150 do                                   -- lookups by key, a tenth of them miss
    local r = db:find("user" .. rnd(SIZE * 1100) .. "@mail" .. (q % 97) .. ".org") or db.rows[rnd(db.n)]
    if r then r.visits = r.visits + 1; hits = hits + 1 end
  end
  local lo = 20 + round * 3                                   -- filters: other closures over the rounds
  local pred = round % 3 == 0 and function(r) return r.balance > 500 and r.plan == "pro" end
    or round % 3 == 1 and function(r) return r.age >= lo and r.age < lo + 10 end
    or function(r) return r.tags[1] == round or r.tags[2] == round end
  for c = 1, #cities do
    local s = db:select(cities[c], pred)
    table.sort(s, function(a, b) if a.balance ~= b.balance then return a.balance < b.balance end return a.id < b.id end)
    for i = 1, math.min(#s, 50) do sum = sum + s[i].balance end
  end
  for i = 1, SIZE * 20 do db:remove(rnd(db.n)) end
  for i = 1, SIZE * 15 do
    db:insert({ email = "new" .. round .. "." .. i .. "@mail.org", city = cities[rnd(#cities)], plan = plans[rnd(4)],
      age = 17 + rnd(60), balance = rnd(100000) / 100, visits = 0, tags = { rnd(50), rnd(50) } })
  end
  if round % 4 == 0 then db:compact() end
  local g = {}                                                -- report: group by plan and city
  for id = 1, db.n do
    local r = db.rows[id]
    if r then
      local k = r.plan .. "/" .. r.city; local e = g[k]
      if not e then e = { n = 0, sum = 0, max = 0 }; g[k] = e end
      e.n = e.n + 1; e.sum = e.sum + r.balance; if r.visits > e.max then e.max = r.visits end
    end
  end
  for _, p in ipairs(plans) do for _, c in ipairs(cities) do local e = g[p .. "/" .. c]; if e then sum = sum + e.sum / e.n + e.max end end end
end
local answer = ("%.4f %d %d"):format(sum, hits, db.alive)
assert(answer == "1279817.1514 818031 482150", answer)
