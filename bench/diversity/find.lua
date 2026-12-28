-- Choose controls and stress workloads for a compiler change.
local read, affinity = dofile((arg[0]:match("^(.*)/") or ".") .. "/profiles.lua")
local usage = "expected COUNTS CASE-ID|OPCODE|OPCODE+OPCODE [all|train|holdout|evaluation] [LIMIT]"
local key, split, limit = assert(arg[2], usage), arg[3] or "all", math.tointeger(arg[4] or 12)
assert(
  #arg <= 4
    and limit
    and limit > 0
    and ({ all = true, train = true, holdout = true, evaluation = true })[split],
  usage
)
local samples, names, metadata = read(arg[1])
local ref, index = nil, {}
for _, sample in ipairs(samples) do
  if sample.id == key then
    ref = sample
  end
end
for i, name in ipairs(names) do
  index[name] = i - 1
end
local n = #names
local op, nextop = key:match("^(%w+)%+(%w+)$")
local target
if not ref then
  if op then
    target = assert(index[op], "unknown opcode") * n + assert(index[nextop], "unknown opcode")
  else
    assert(index[key], "unknown case or opcode: " .. key)
  end
end
local scores = {}
for _, sample in ipairs(samples) do
  if sample ~= ref and (split == "all" or split == sample.split) then
    local count, score
    if ref then
      score = affinity(ref, sample)
    elseif target then
      score = (sample.v[target] or 0) ^ 2
      count = math.floor(score * (sample.total - 1) + 0.5)
    else
      count = sample.histogram[index[key]] or 0
      score = count / sample.total
    end
    if ref or score > 0 then
      scores[#scores + 1] =
        { id = sample.id, split = sample.split, total = sample.total, score = score, count = count }
    end
  end
end
table.sort(scores, function(a, b)
  if a.score == b.score then
    return a.id < b.id
  end
  return a.score > b.score
end)
if arg.compact then
  print(("%s split=%s matches=%d"):format(key, split, #scores))
  print("case", ref and "similarity" or "count\tshare")
  for i = 1, math.min(limit, #scores) do
    local r = scores[i]
    print(r.id, (r.count and r.count .. "\t" or "") .. ("%.4g"):format(r.score))
  end
  return
end
print(metadata[1])
print("# query " .. key .. " split=" .. split .. " matches=" .. #scores)
print("case", "split", "dispatches", ref and "similarity" or "occurrences\tshare")
for i = 1, math.min(limit, #scores) do
  local r = scores[i]
  print(r.id, r.split, r.total, (r.count and r.count .. "\t" or "") .. ("%.9f"):format(r.score))
end
