-- testes-jit/fuzzgen_xpcall.lua SEED: the programs of fuzzgen_pret.lua with 'xpcall' and a handler
OPEN, XP = true, true
dofile((arg[0]:match(".*/") or "") .. "fuzzgen_pcall.lua")
