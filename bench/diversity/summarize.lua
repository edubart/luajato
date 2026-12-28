return function(dir, input, audit, cov)
  local read, affinity = dofile(dir .. "profiles.lua")
  local samples, names, metadata, opUse, edgeUse = read(input)
  local n = #names
  local function update(x, y, score)
    if not x.best or score > x.best then
      x.best, x.neighbor = score, y.id
    end
    if y.split == "train" and (not x.train or score > x.train) then
      x.train, x.nearest = score, y.id
    end
  end
  for i, x in ipairs(samples) do
    for j = i + 1, #samples do
      local y = samples[j]
      local score = affinity(x, y)
      update(x, y, score)
      update(y, x, score)
    end
  end

  cov:write(table.concat(metadata, "\n"), "\nkind\tfeature\ttrain\tholdout\tevaluation\n")
  local function coverage(features, isOp)
    local count, train, eval, new = 0, 0, 0, 0
    for k = 0, (isOp and n or n * n) - 1 do
      local uses = features[k]
      if uses then
        count = count + 1
        if uses.train > 0 then
          train = train + 1
        end
        if uses.evaluation > 0 then
          eval = eval + 1
          if uses.train == 0 then
            new = new + 1
          end
        end
      end
      if uses or isOp then
        local label = isOp and names[k + 1] or names[k // n + 1] .. "+" .. names[k % n + 1]
        cov:write(
          isOp and "opcode" or "bigram",
          "\t",
          label,
          "\t",
          uses and uses.train or 0,
          "\t",
          uses and uses.holdout or 0,
          "\t",
          uses and uses.evaluation or 0,
          "\n"
        )
      end
    end
    return ("%d train=%d evaluation=%d evaluation_new=%d"):format(count, train, eval, new)
  end
  audit:write(
    table.concat(metadata, "\n"),
    "\n# opcodes=",
    n,
    " observed=",
    coverage(opUse, true),
    "\n# bigrams=",
    coverage(edgeUse, false),
    "\n"
  )
  audit:write(
    "case\tsplit\tdispatches\topcodes\tbigrams\tnearest_train\tsimilarity\tnearest_other\tother_similarity\tdominant_opcode\tdominant_pct\tc_calls\n"
  )
  for _, x in ipairs(samples) do
    audit:write(
      ("%s\t%s\t%d\t%d\t%d\t%s\t%.9f\t%s\t%.9f\t%s\t%.5f\t%s\n"):format(
        x.id,
        x.split,
        x.total,
        x.opcodes,
        #x.keys,
        x.nearest,
        x.train,
        x.neighbor,
        x.best,
        x.dominant,
        x.pct,
        x.calls
      )
    )
  end
  audit:write("# cases=", #samples, "\n")
  assert(audit:flush())
  assert(cov:flush())
  return samples, edgeUse
end
