/*
** testes-jit/mini.c -- a program that embeds miniqlua.h (mini.sh): the API from
** a file without LUA_IMPL
*/
#include <stdio.h>

#include "miniqlua.h"

static int twice (lua_State *L) {
  lua_pushinteger(L, 2 * luaL_checkinteger(L, 1));
  return 1;
}

/* loops, calls of C, metamethods, errors and coroutines, all long enough for the
   JIT, and slow paths that would fill a small C stack if they did not return */
static const char program[] =
  "local mt = {__index = function (_, k) return k end,\n"
  "            __call = function (_, x) return x end}\n"
  "local t, s = setmetatable({}, mt), 0\n"
  "for i = 1, 300000 do s = s + t[i] + twice(i) + t(1); t[1] = nil end\n"
  "assert(s == 3 * 300000 * 300001 // 2 + 300000)\n"
  "for i = 1, 20000 do assert(not pcall(error, i)) end\n"
  "local co = coroutine.wrap(function () for i = 1, 1e9 do coroutine.yield(i) end end)\n"
  "for i = 1, 20000 do assert(co() == i) end\n"
  "local o = {}; for i = 1, 20000 do o[i] = ('%d'):format(i) end; table.sort(o)\n"
  "assert(o[1] == '1' and o[20000] == '9999' and #table.concat(o) == 88894)\n"
  "return 0.1 + 0.2 == 0.3";

int main (void) {
  int round;
  for (round = 0; round < 3; round++) {
    lua_State *L = luaL_newstate();
    if (L == NULL) return 1;
    luaL_openlibs(L);
    lua_register(L, "twice", twice);
    if (luaL_dostring(L, program) != LUA_OK) {
      printf("%s\n", lua_tostring(L, -1));
      return 1;
    }
    if (lua_toboolean(L, -1)) printf("wrong result\n");
    lua_close(L);
  }
  return 0;
}
