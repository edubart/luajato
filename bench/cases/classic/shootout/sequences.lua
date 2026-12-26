-- train
local M = {}
-- In-memory string workloads on deterministic synthetic records.
local function generate(n)
  local state = 42
  local a = {}
  for i = 1, n do
    state = (3877 * state + 29573) % 139968
    local u = state / 139968
    a[i] = u < 0.302954942668 and "a"
      or u < 0.50094324316 and "c"
      or u < 0.6984905497992 and "g"
      or "t"
  end
  return table.concat(a)
end
local seq = generate(12000)
local function checksum(s)
  local n = 0
  for i = 1, #s do
    n = (n * 31 + s:byte(i)) % 10000019
  end
  return n
end
function M.fasta()
  local str = generate(18000)
  local lines = { ">synthetic" }
  for i = 1, #str, 60 do
    lines[#lines + 1] = str:sub(i, i + 59)
  end
  return checksum(table.concat(lines, "\n"))
end
function M.revcomp()
  local map = { a = "t", c = "g", g = "c", t = "a" }
  local function reverse(s)
    return (s:reverse():gsub(".", map))
  end
  local r = reverse(seq)
  assert(reverse(r) == seq)
  return checksum(r)
end
function M.regex_redux()
  -- Lua patterns have no alternation. Merge successive matches from each arm.
  local s = seq .. ("agggtaaatttacccttHaNaNDaNt"):rep(20)
  local counts = {}
  for _, pair in ipairs({
    { "agggtaaa", "tttaccct" },
    { "[cgt]gggtaaa", "tttaccc[acg]" },
    { "a[act]ggtaaa", "tttacc[agt]t" },
    { "ag[act]gtaaa", "tttac[agt]ct" },
    { "agg[act]taaa", "ttta[agt]cct" },
    { "aggg[acg]aaa", "ttt[cgt]ccct" },
    { "agggt[cgt]aa", "tt[acg]accct" },
    { "agggta[cgt]a", "t[acg]taccct" },
    { "agggtaa[cgt]", "[acg]ttaccct" },
  }) do
    local n, pos = 0, 1
    while true do
      local a, b = s:find(pair[1], pos), s:find(pair[2], pos)
      if not (a or b) then
        break
      end
      pos = math.min(a or b, b or a) + 8
      n = n + 1
    end
    counts[#counts + 1] = n
  end
  local replaced = s:gsub("tHa[Nt]", "<4>")
    :gsub("aND", "<3>")
    :gsub("caN", "<3>")
    :gsub("Ha[DS]", "<3>")
    :gsub("WaS", "<3>")
    :gsub("a[NSt]", "<2>")
    :gsub("BY", "<2>")
    :gsub("<[^>]*>", "|")
    :gsub("|[^|]+|", "-")
  return table.concat(counts, ",") .. ":" .. #replaced
end
return M
