-- Actors: coroutines with mailboxes, messages of several shapes, a cache with least recently used order.
-- SIZE is thousands of messages.  Coroutines, closures, varargs, short strings, pcall.
local SIZE = 6000
local seed = 77
local function rnd(n) seed = (seed * 16807) % 2147483647; return seed % n + 1 end
local yield, resume, create = coroutine.yield, coroutine.resume, coroutine.create
local actors, ready, qh, qt, sent = {}, {}, 1, 0, 0
local function send(to, kind, ...)
  local a = actors[to]; a.t = a.t + 1; a.box[a.t] = { kind = kind, n = select("#", ...), ... }; sent = sent + 1
  if not a.on then a.on = true; qt = qt + 1; ready[qt] = a end
end
local function receive() return yield() end
local function spawn(f, ...)
  local a = { box = {}, h = 1, t = 0, on = false, id = #actors + 1 }; actors[a.id] = a
  a.co = create(f); assert(resume(a.co, a, ...)); return a.id
end
local Lru = {}; Lru.__index = Lru
function Lru.new(cap) local h = {}; h.next, h.prev = h, h; return setmetatable({ map = {}, head = h, n = 0, cap = cap, hit = 0, miss = 0 }, Lru) end
local function unlink(e) e.prev.next, e.next.prev = e.next, e.prev end
function Lru:front(e) local h = self.head; e.next, e.prev = h.next, h; h.next.prev = e; h.next = e end
function Lru:get(k) local e = self.map[k]; if not e then self.miss = self.miss + 1; return nil end self.hit = self.hit + 1; unlink(e); self:front(e); return e.v end
function Lru:put(k, v)
  if self.n >= self.cap then local l = self.head.prev; unlink(l); self.map[l.k] = nil; self.n = self.n - 1 end
  local e = { k = k, v = v }; self.map[k] = e; self:front(e); self.n = self.n + 1
end
local cache, total, failures = Lru.new(5000), 0, 0
local handlers = {
  add = function(st, a, b) st.sum = st.sum + a + (b or 0) end,
  name = function(st, s) st.names = (st.names or 0) + #s end,
  bad = function(st, x) if x % 3 == 0 then error({ code = x }) end st.sum = st.sum + 1 end,
  look = function(st, k) local v = cache:get(k); if not v then v = #k * 7; cache:put(k, v) end st.sum = st.sum + v end,
}
local function worker(self, peers)
  local st = { sum = 0 }
  while true do
    local m = receive()
    local ok, e = pcall(handlers[m.kind], st, unpack and unpack(m, 1, m.n) or table.unpack(m, 1, m.n))
    if not ok then failures = failures + e.code % 7 end
    if st.sum > 1e4 then total = total + st.sum; st.sum = 0 end
  end
end
for i = 1, 400 do spawn(worker, i) end
local n = SIZE * 1000
while sent < n do
  for i = 1, 200 do
    local r, w = rnd(10), rnd(400)
    if r <= 4 then send(w, "add", rnd(100), r > 2 and rnd(9) or nil)
    elseif r <= 6 then send(w, "name", "n" .. rnd(2000))
    elseif r == 7 then send(w, "bad", rnd(1000))
    else send(w, "look", "key" .. (rnd(3) == 1 and rnd(40000) or rnd(4000))) end
  end
  while qh <= qt do
    local a = ready[qh]; ready[qh] = nil; qh = qh + 1; a.on = false
    while a.h <= a.t do local m = a.box[a.h]; a.box[a.h] = nil; a.h = a.h + 1; assert(resume(a.co, m)) end
    a.h, a.t = 1, 0
  end
  qh, qt = 1, 0
end
local answer = table.concat({ sent, total, failures, cache.hit, cache.miss }, " ")
assert(answer == "6000000 208476535 601817 937898 862433", answer)
