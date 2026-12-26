-- Lua 5.1 syntax. Each builder returns a request generator, a stateful
-- implementation, and a second, independently computed reference response.
local scenarios = {}

function scenarios.checkout()
  local json = require("dkjson")
  local balances, totals = {}, {}
  local function generate(rand, shape)
    local user = rand(shape == 1 and 32 or 512)
    local coupon = shape == 3 and rand(4) or 0
    local items, bill = {}, 0
    for i = 1, rand(shape == 2 and 16 or 4) do
      local sku, n = rand(900), rand(5)
      local price = 100 + (sku * 37) % 127
      bill = bill + n * price
      if shape == 3 and i % 2 == 1 then
        items[i] = ('{"sku":%d,"n":%d}'):format(sku, n)
      else
        items[i] = ("[%d,%d]"):format(sku, n)
      end
    end
    return {
      wire = ('{"user":%d,"coupon":%d,"items":[%s]}'):format(
        user,
        coupon,
        table.concat(items, ",")
      ),
      user = user,
      charge = bill - math.ceil(bill * coupon / 10),
    }
  end
  local function request(q)
    local cart = assert(json.decode(q.wire))
    local sum = 0
    for _, item in ipairs(cart.items) do
      local id = item.sku or item[1]
      sum = sum + (item.n or item[2]) * (100 + (id * 37) % 127)
    end
    local charge = math.floor(sum * (10 - cart.coupon) / 10)
    local paid = (balances[cart.user] or 0) + charge
    balances[cart.user] = paid
    return json.encode({ cart.user, charge, paid })
  end
  local function expected(q)
    local id = q.user
    totals[id] = (totals[id] or 0) + q.charge
    return ("[%d,%d,%d]"):format(id, q.charge, totals[id])
  end
  return generate, request, expected
end

function scenarios.simulation()
  local class, lume = require("middleclass"), require("lume")
  local Actor = class("Actor")
  function Actor:initialize(i)
    self.x, self.v = i * 13, 1
  end
  function Actor:drive(a)
    self.v = lume.clamp(self.v + a, 0, 48)
  end
  local Courier = class("Courier", Actor)
  function Courier:drive(a)
    Actor.drive(self, a * 2)
  end
  local Truck = class("Truck", Actor)
  function Truck:drive(a)
    Actor.drive(self, a - 1)
  end
  local actors, x, v = {}, {}, {}
  for i = 1, 320 do
    local C = i <= 192 and Actor or i % 2 == 0 and Courier or Truck
    actors[i], x[i], v[i] = C(i), i * 13, 1
  end
  local function generate(rand, shape)
    return { n = shape == 1 and 96 or shape == 2 and 192 or 320, a = rand(9) - 5, lane = rand(7) - 1 }
  end
  local function request(q)
    local best, lead, speed, distance = -1, 0, 0, 0
    for i = 1, q.n do
      local obj = actors[i]
      obj:drive(i % 7 == q.lane and -4 or q.a)
      obj.x = obj.x + obj.v
      if obj.x > best then
        lead, best = i, obj.x
      end
      speed, distance = speed + obj.v, distance + obj.x
    end
    return ("%d:%d:%d:%d"):format(lead, best, speed, distance)
  end
  local function expected(q)
    local lead, sum, travel = q.n, 0, 0
    for i = q.n, 1, -1 do
      local a = (i - q.lane) % 7 == 0 and -4 or q.a
      if i > 192 then
        if i % 2 == 1 then
          a = a - 1
        else
          a = a + a
        end
      end
      v[i] = math.max(0, math.min(48, v[i] + a))
      x[i] = x[i] + v[i]
      if x[i] >= x[lead] then
        lead = i
      end
      sum, travel = sum + v[i], travel + x[i]
    end
    return table.concat({ lead, x[lead], sum, travel }, ":")
  end
  return generate, request, expected
end

function scenarios.storefront()
  local et = require("etlua")
  local cache = {}
  local function generate(rand, shape)
    local page = rand(shape == 3 and 96 or 6)
    local rows, out = {}, {}
    for i = 1, rand(shape == 2 and 56 or 10) + 4 do
      local sku, price = rand(7000), rand(1500)
      rows[i] = { title = "A & B <" .. sku .. ">", price = price }
      out[i] = ("<li>A &amp; B &lt;%d&gt;: %d</li>"):format(sku, price)
    end
    return { page = page, rows = rows, html = '<ul id="list-'
      .. page
      .. '">'
      .. table.concat(out)
      .. "</ul>" }
  end
  local function request(q)
    local slot = q.page % 16
    local entry = cache[slot]
    if not entry or entry.id ~= q.page then
      local src = '<ul id="list-'
        .. q.page
        .. '"><% for _,item in ipairs(rows) do %><li><%= item.title %>: <%= item.price %></li><% end %></ul>'
      entry = { id = q.page, render = assert(et.compile(src)) }
      cache[slot] = entry
    end
    return entry.render({ rows = q.rows })
  end
  return generate, request, function(q)
    return q.html
  end
end

function scenarios.inventory()
  local ledger, model = {}, {}
  local id, delta, count
  local parser = require("slaxml"):parser({
    attribute = function(k, v)
      if k == "sku" then
        id = tonumber(v)
      else
        delta = tonumber(v)
      end
    end,
    closeElement = function(name)
      if name == "move" then
        ledger[id] = (ledger[id] or 0) + delta
        count = count + 1
      end
    end,
  })
  local function generate(rand, shape)
    local xml, changes, ids = {}, {}, {}
    for i = 1, rand(shape == 2 and 18 or 5) + 1 do
      local sku, n = rand(shape == 1 and 32 or 512), rand(20)
      if shape == 3 and i % 2 == 0 then
        n = -n
      end
      changes[sku] = (changes[sku] or 0) + n
      ids[i] = sku
      xml[i] = (
        shape == 3 and '<move qty="%d" sku="%d"><note>R&amp;D</note></move>'
        or '<move qty="%d" sku="%d"/>'
      ):format(n, sku)
    end
    return { wire = "<batch>" .. table.concat(xml) .. "</batch>", changes = changes, ids = ids }
  end
  local function request(q)
    count = 0
    parser:parse(q.wire)
    assert(count == #q.ids)
    local out = {}
    for i, sku in ipairs(q.ids) do
      out[i] = ledger[sku]
    end
    return table.concat(out, ",")
  end
  local function expected(q)
    for sku, n in pairs(q.changes) do
      model[sku] = (model[sku] or 0) + n
    end
    local out = {}
    for i = 1, #q.ids do
      out[i] = model[q.ids[i]]
    end
    return table.concat(out, ",")
  end
  return generate, request, expected
end
return scenarios
