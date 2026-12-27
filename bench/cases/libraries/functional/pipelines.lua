-- holdout
-- train: paginated_stream short_circuit
local M = {}
local fun = require("fun")

function M.log_selection()
  local lines = {}
  for i = 1, 2400 do
    lines[i] = (i % 6 == 0 and "warn" or "info") .. " request=" .. i
  end
  local ids = fun
    .iter(lines)
    :grep("^warn ")
    :map(function(line)
      return tonumber(line:match("=(%d+)$"))
    end)
    :totable()
  assert(#ids == 400)
  local sum = 0
  for i, v in ipairs(ids) do
    assert(v == 6 * i)
    sum = sum + v
  end
  return sum
end

function M.paginated_stream()
  -- Skip consumed events and stop the producer at the first boundary.
  local calls = 0
  local page = fun
    .tabulate(function(i)
      calls = calls + 1
      return i
    end)
    :drop_while(function(x)
      return x < 2000
    end)
    :take_while(function(x)
      return x < 3500
    end)
    :totable()
  assert(#page == 1500 and page[1] == 2000 and page[1500] == 3499 and calls == 3501)
  return fun.iter(page):sum()
end

function M.product_index()
  local lookup = fun
    .range(1, 1700)
    :map(function(i)
      return "p" .. i, { key = i, price = i % 100 }
    end)
    :tomap()
  local s = 0
  for i = 1, 1700 do
    local row = lookup["p" .. i]
    assert(row.key == i and row.price == i % 100)
    s = s + i * row.price
  end
  return s
end

function M.short_circuit()
  local events = fun.range(1, 1024)
  local total = 0
  for boundary = 32, 1024, 32 do
    local visited = 0
    local found = events:any(function(i)
      visited = visited + 1
      return i == boundary
    end)
    assert(found and visited == boundary)
    total = total + visited
  end
  return total
end
return M
