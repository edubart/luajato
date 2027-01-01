-- Code that never runs may be anything, also an opcode that does not exist or a jump to nowhere:
-- such a function stays in the interpreter
local function f (x)
  do return x + 1 end
  local y = 12345
  return y
end
local LOADI, JMP = 1, 56  -- (as in lopcodes.h)
local code = string.dump(f, true)
local dead = string.pack("<I4", (12345 + 65535) << 15 | 1 << 7 | LOADI)
local at = code:find(dead, 1, true)
assert(at, "no LOADI")
local function run (name, w)
  local g = assert(load(code:sub(1, at - 1) .. string.pack("<I4", w) .. code:sub(at + 4), "=m", "b"))
  local n = 0
  for i = 1, 1500 do n = n + g(i) end
  print(name, n)
end
run("as it was", (string.unpack("<I4", dead)))
for op = 85, 127 do run("opcode " .. op, op) end
run("far jump", (0xffffff << 8 | JMP) & 0xffffffff)
run("far jump back", JMP)
