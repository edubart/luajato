-- Bhattacharyya coefficient. Dot product in square-root probability space.
-- Fixed edge order and lexicographic tie breaking keep regeneration stable.
local function affinity(a, b)
  if #a.keys > #b.keys then
    a, b = b, a
  end
  local result = 0.0
  for _, k in ipairs(a.keys) do
    local y = b.v[k]
    if y then
      result = result + a.v[k] * y
    end
  end
  return math.min(1, result)
end
local function read(input)
  local file <close> = assert(io.open(input))
  local metadata = {}
  for _, key in ipairs({ "suite", "vm", "profiler" }) do
    local line = assert(file:read("l"))
    assert(#(line:match("^# " .. key .. " (%x+)$") or "") == 64, "bad " .. key)
    metadata[#metadata + 1] = line
  end
  local codes = assert(file:read("l"):match("^# names (.+)$"))
  local names, seen = {}, {}
  for name in codes:gmatch("[%u%d_]+") do
    assert(not seen[name], "duplicate opcode")
    names[#names + 1], seen[name] = name, true
  end
  local n = #names
  assert(n > 0 and table.concat(names, ",") == codes, "bad opcode names")
  assert(file:read("l") == "case\tsplit\tc_calls\tfirst\tedges", "bad raw columns")

  -- Count the number of distinct cases in which each feature appears.
  local opUse, edgeUse = {}, {}
  local function observe(use, k, split)
    local x = use[k]
    if not x then
      x = { train = 0, holdout = 0, evaluation = 0 }
      use[k] = x
    end
    x[split] = x[split] + 1
  end
  local samples, ended, trains = {}, false, 0
  for line in file:lines() do
    assert(not ended, "unexpected row after totals")
    if line:match("^# cases=") then
      assert(tonumber(line:match("^# cases=(%d+)$")) == #samples, "unfinished audit")
      ended = true
    else
      local id, split, calls, first, text =
        line:match("^([%w_]+/[%w_]+/[%w_%-]+)\t(%a+)\t(%d+)\t(%d+)\t(.+)$")
      assert(id and (split == "train" or split == "holdout" or split == "evaluation"), "bad row")
      assert(#samples == 0 or samples[#samples].id < id, "duplicate or out-of-order case")
      first = assert(math.tointeger(first))
      assert(first < n, "bad initial opcode")
      if split == "train" then
        trains = trains + 1
      end
      assert(text:match("^%d.+%d$") and not text:find(",,"), "bad edge list")
      local keys, edges, op, out = {}, {}, { [first] = 1 }, {}
      -- Reject disconnected cycles, even when their flow balances.
      local parent = {}
      local function root(i)
        while parent[i] do
          i = parent[i]
        end
        return i
      end
      local total, last = 1, -1
      for item in text:gmatch("[^,]+") do
        local k, count = item:match("^(%d+)=(%d+)$")
        k, count = math.tointeger(k), math.tointeger(count)
        assert(
          k and count and k > last and k < n * n and count > 0 and count < math.maxinteger - total,
          "invalid edge for " .. id
        )
        local a, b = k // n, k % n
        local left, right = root(a), root(b)
        if left ~= right then
          parent[left] = right
        end
        total, last = total + count, k
        keys[#keys + 1] = k
        edges[k] = count
        op[b] = (op[b] or 0) + count
        out[a] = (out[a] or 0) + count
        observe(edgeUse, k, split)
      end
      local kinds, peak, dominant = 0, 0
      for i = 0, n - 1 do
        local freq = op[i] or 0
        -- Every dispatch except the last must have an outgoing edge.
        local imbalance = freq - (out[i] or 0)
        assert(imbalance == 0 or imbalance == 1, "unbalanced edge counts for " .. id)
        if freq > 0 then
          assert(root(i) == root(first), "disconnected dispatches for " .. id)
          observe(opUse, i, split)
          kinds = kinds + 1
          if freq > peak then
            peak, dominant = freq, names[i + 1]
          end
        end
      end
      assert(total > 1, "need at least two dispatches for " .. id)
      local frequencies = {}
      for _, k in ipairs(keys) do
        frequencies[k] = edges[k]
        edges[k] = math.sqrt(edges[k] / (total - 1))
      end
      samples[#samples + 1] = {
        id = id,
        split = split,
        total = total,
        keys = keys,
        v = edges,
        frequencies = frequencies,
        opcodes = kinds,
        histogram = op,
        dominant = dominant,
        pct = 100 * peak / total,
        calls = calls,
      }
    end
  end
  assert(ended and trains >= 2, "need a complete audit with at least two training cases")

  return samples, names, metadata, opUse, edgeUse
end
return read, affinity
