-- testes-jit/fuzzgen_tostr.lua SEED: the programs of fuzzgen_pcall.lua, whose loops also call
-- functions by 'tostring' ('__tostring')
TOSTR = true
dofile((arg[0]:match(".*/") or "") .. "fuzzgen_pcall.lua")
