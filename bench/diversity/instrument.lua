-- Insert counters into a temporary, checksum-verified PUC Lua tree.
-- Compile these only into the optional audit VM, never a measurement VM.
local function change(file, marker, replacement)
  local path = arg[1] .. "/src/" .. file
  local f = assert(io.open(path))
  local body = assert(f:read("a"))
  assert(f:close())
  local first, last = body:find(marker, 1, true)
  assert(first and not body:find(marker, last + 1, true), "unexpected source in " .. file)
  f = assert(io.open(path, "w"))
  assert(f:write(body:sub(1, first - 1), replacement, body:sub(last + 1)))
  assert(f:close())
end

local counters = [[
#include "lopnames.h"
static unsigned long long edges[NUM_OPCODES][NUM_OPCODES];
static int previous = -1, initial = -1;
int bench_active;
unsigned long long bench_c_calls;

/* Each process profiles exactly one invocation in one Lua global state.
   The stream crosses Lua function, C callback and coroutine boundaries. */
static void bench_fetch(int op) {
  if (!bench_active) return;
  if (previous < 0) initial = op;
  else edges[previous][op]++;
  previous = op;
}

int bench_capture(lua_State *L) {
  int a, b;
  char sep = '	';
  if (initial >= 0 || bench_active || lua_gettop(L) != 1)
    return lua_error(L);
  bench_active = 1;
  lua_call(L, 0, LUA_MULTRET);
  bench_active = 0;
  printf("%llu\t%d", bench_c_calls, initial);
  for (a=0; a<NUM_OPCODES; a++)
    for (b=0; b<NUM_OPCODES; b++)
      if (edges[a][b]) {
        printf("%c%d=%llu", sep, a * NUM_OPCODES + b, edges[a][b]);
        sep = ',';
      }
  return lua_gettop(L);
}

int bench_names(lua_State *L) {
  int i;
  for (i=0; i<NUM_OPCODES; i++) printf("%s%s",i?",":"",opnames[i]);
  return 0;
}
]]
change("lvm.c", '#include "lvm.h"', '#include "lvm.h"\n' .. counters)
local fetch = "  i = *(pc++); \\"
change("lvm.c", fetch, fetch .. "\n  bench_fetch(GET_OPCODE(i)); \\")
local native = "  n = (*f)(L);  /* do the actual call */"
change("ldo.c", native, [[
  {
    extern int bench_active;
    extern unsigned long long bench_c_calls;
    if (bench_active) bench_c_calls++;
  }
]] .. native)
local open = "  luai_openlibs(L);"
change("lua.c", open, open .. "\n" .. [[
  {
    extern int bench_capture(lua_State *);
    extern int bench_names(lua_State *);
    lua_register(L, "bench_capture", bench_capture);
    lua_register(L, "bench_names", bench_names);
  }
]])
