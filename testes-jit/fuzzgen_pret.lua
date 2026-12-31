-- testes-jit/fuzzgen_pret.lua SEED: the programs of fuzzgen_pcall.lua, where all results of a
-- 'pcall' go on to a return, a call or a table
OPEN = true
dofile((arg[0]:match(".*/") or "") .. "fuzzgen_pcall.lua")
