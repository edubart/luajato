--[[
** $Id: miniqlua.lua $
** Writes QLua as a single file, for programs that embed it
** See Copyright Notice in lua.h
**
** usage: lua_boot miniqlua.lua miniqlua.h {CONDITION STENCILS}
** ('make miniqlua.h')
**
** The file is 'onelua.c' plus the JIT with its stencils ready made, so its
** user needs no build step.  STENCILS is the ljit_stencils.h of a build and
** CONDITION, for '#if', says for which machine, system and compiler that is.
** Where none is true the file is the plain interpreter.
** Each header comes once, where it is first included.  All source files
** are one for the compiler then, but each must see the macros that it sees
** when it is compiled alone, so:
** - at the end of a file its own macros go; one that also a header has gets
**   its old value back;
** - what a header has after its '#endif  / * <name>_h * /' depends on the
**   file that includes it, and is repeated for each.
--]]

-- files that the makefile compiles with ljit_inline.h in front
local INLINE = { lapi = "", lobject = "" }  -- (with every compiler)
for f in ("lauxlib lcorolib ldo lstring lstrlib ltable lvm"):gmatch("%a+") do
  INLINE[f] = " && !defined(__clang__)"
end

-- names of functions and types that earlier files have; those of the system
local taken = { vfork = true }

local function read (name)
  local f = assert(io.open(name, "rb"))
  local s = f:read("a"):gsub("\r\n", "\n")
  f:close()
  return s
end

local out = {}
local function w (s) out[#out + 1] = s end

-- all stencils that were given, and the condition that there are some
local stencils, known = {}, {}
for i = 2, #arg, 2 do
  -- (decimal numbers, no comments and spaces: two thirds of the size)
  local s = read(arg[i + 1]):gsub("0x(%x%x),", function (x) return tonumber(x, 16) .. "," end)
              :gsub("\n  +", "\n"):gsub("%s*/%*[^\n]-%*/", ""):gsub("([{,]) ", "%1")
  known[#known + 1] = "(" .. arg[i] .. ")"
  stencils[i // 2] = (i == 2 and "#if " or "#elif ") .. arg[i] .. "\n" .. s
end
stencils = table.concat(stencils) .. "#endif\n"

local hmacros = {}  -- macros of the headers that were written
local seen = {}  -- headers that were written: what follows their guard
local macros  -- macros of the current source file, in their order

local function note (line)
  local d, name = line:match("^%s*#%s*(%a+)%s+([%w_]+)")
  if d ~= "define" and d ~= "undef" then return end
  if not macros then hmacros[name] = true
  elseif not macros[name] and not name:match("_h$") then
    macros[name] = true; macros[#macros + 1] = name
  end
end

-- the function (not one that is only declared) or type that a line defines
local function defined (line)
  local s = line:gsub("__attribute__%(%b()%) *", "")
  return s:match("^typedef .-([%w_]+);") or s:match("^} ([%w_]+);") or
         (not s:find("^%u+ ") and not s:find(";$") and  -- (YES, NO: ljit_inline.h)
          s:match("^%a[%w_ ]*[ *](%l[%w_]+) %("))
end

local expand

local function include (name)
  local base = name:match("^(.*)%.h$")
  local s = seen[name]
  if name == "ljit_stencils.h" then
    if not s then w(stencils) end
    seen[name] = ""
    return
  end
  if not s then
    s = read(name)
    if base and name ~= "ljit_table.h" and  -- (a part of ltablib.c)
       s:find("\n#ifndef " .. base .. "_h\n", 1, true) then
      local once, after = s:match("^(.*\n#endif%s+/%* " .. base .. "_h %*/\n)(.*)$")
      seen[name] = after or ""
      local file = macros
      macros = nil
      expand(once or s)
      macros = file
      s = seen[name]
    else return expand(s) end
  end
  -- (each time: the one before may be in an '#if' that is false)
  if macros then expand(s) end
end

function expand (s)
  -- (the allocator of the 'lua' program may be in the file or not)
  s = s:gsub("__attribute__%(%(weak%)%);  /%* NULL without lrpalloc%.o %*/", "LRP_WEAK;")
  for line in s:gmatch("([^\n]*)\n") do
    local name = line:match('^%s*#%s*include%s+"([^"]+)"')
    if name then include(name)
    else
      note(line); w(line); w("\n")
    end
  end
end

local function source (name)
  local base = name:match("^(.*)%.c$")
  local start = #out + 1
  w("")
  macros = {}
  if INLINE[base] then
    w("#if defined(LUA_USE_JIT)" .. INLINE[base] .. "\n#define INLINE_" .. base .. "\n")
    macros[1] = "INLINE_" .. base
    include("ljit_inline.h")
    w("#endif\n")
  end
  local first = #out + 1
  include(name)
  local names, new = {}, ""
  for i = first, #out do
    local m = defined(out[i])
    if m and not names[m] and not m:find("^lua") and m ~= "lrp_alloc" then
      names[m] = true
      if taken[m] then  -- the name of an earlier file: this one gets its own
        new = new .. "#define " .. m .. "\t" .. base .. "_" .. m .. "\n"
        macros[#macros + 1] = m
      end
    end
  end
  for m in pairs(names) do taken[m] = true end
  local save = {}
  for _, m in ipairs(macros) do
    if hmacros[m] then
      save[#save + 1] = '#pragma push_macro("' .. m .. '")\n'
      w('#pragma pop_macro("' .. m .. '")\n')
    else w("#undef " .. m .. "\n") end
  end
  out[start] = "\n/* " .. name .. " */\n" .. new .. table.concat(save)
  macros = nil
end

w[[
/*
** miniqlua.h -- QLua, Lua 5.5 with a JIT compiler, in a single file
** Generated by miniqlua.lua from https://github.com/edubart/qlua
**
** Include it wherever you use the Lua API.  In one C file, best one of its
** own (its internal names could be names of yours), with this before any
** other header:
**
**   #define LUA_IMPL
**   #include "miniqlua.h"
**
** and compile that file with optimization (-O2 or -O3).
**
** The machine code that the JIT copies is ready made in this file, so the
** JIT needs one of these: ]]
w(table.concat(known, "\n**   or ") .. "\n")
w[[
** Anything else, C++ too, gets the plain interpreter.  'luaJ_...' is
** internal; the API, the language and the libraries are those of Lua 5.5.
**
** Options, defined before the file is included:
**   LUA_MAKE_LUA      the 'lua' program, too (with its 'main')
**   LUA_NO_JIT        the plain interpreter
**   LUA_USE_JIT       an error, not the interpreter, where there is no JIT
**   LUA_USE_LRPALLOC  'luaL_newstate' uses QLua's own allocator, faster than
**                     most C libraries', but ONLY for programs where a
**                     single thread uses Lua.  LUA_MAKE_LUA includes it.
**                     Define it in every file that includes this one
** and those of luaconf.h, such as LUA_USE_LINUX, which the system sets if
** you define none.
**
** License: MIT, see the end of lua.h below
*/

/* the system */
#if !defined(LUA_USE_WINDOWS) && !defined(LUA_USE_LINUX) &&  \
    !defined(LUA_USE_MACOSX) && !defined(LUA_USE_IOS) &&  \
    !defined(LUA_USE_POSIX) && !defined(LUA_USE_C89)
#if defined(__linux__)
#define LUA_USE_LINUX
#elif defined(__APPLE__)
#define LUA_USE_MACOSX
#elif defined(__unix__)
#define LUA_USE_POSIX
#define LUA_USE_DLOPEN
#endif
#endif

#if defined(LUA_MAKE_LUA) && !defined(LUA_USE_LRPALLOC) && defined(__GNUC__)
#define LUA_USE_LRPALLOC
#endif

#if defined(LUA_IMPL)

#if defined(__linux__) && !defined(_GNU_SOURCE)
#define _GNU_SOURCE
#endif

]]
known = #known > 0 and table.concat(known, " ||  \\\n     ") or "0"
w("#if !defined(LUA_NO_JIT) && !defined(__cplusplus) &&  \\\n    (" .. known .. ")\n")
w[[
#if !defined(LUA_USE_JIT)
#define LUA_USE_JIT
#endif
#elif defined(LUA_USE_JIT)
#error "miniqlua.h has no JIT for this compiler and machine"
#endif

#if defined(__GNUC__)
#pragma GCC diagnostic push
#pragma GCC diagnostic ignored "-Wunused-function"
#pragma GCC diagnostic ignored "-Wpedantic"
#if defined(__clang__)
#pragma GCC diagnostic ignored "-Wstatic-in-inline"
#else
#pragma GCC diagnostic ignored "-Wmaybe-uninitialized"
#if __GNUC__ >= 15
#pragma GCC diagnostic ignored "-Wmaybe-musttail-local-addr"
#endif
#pragma GCC push_options
#if defined(__FP_FAST_FMA)
/* a fused multiply-add would give other results than compiled code */
#pragma GCC optimize ("fp-contract=off")
#endif
#endif
#endif
#if defined(LUA_USE_JIT)
#define STRCACHE_N	128
#define STRCACHE_M	2
#endif
#if defined(LUA_USE_LRPALLOC)
#define LRP_WEAK	/* empty */
#else
#define LRP_WEAK	__attribute__((weak))
#endif

#define LUA_CORE
#define LUA_LIB
#define ljit_c
]]
include("lprefix.h")
w("#endif\n\n#if defined(__cplusplus)\nextern \"C\" {\n#endif\n")
for h in ("luaconf lua lauxlib lualib"):gmatch("%a+") do include(h .. ".h") end
w("#if defined(LUA_USE_LRPALLOC)\n")
include("lrpalloc.h")
w[[
#endif
#if defined(__cplusplus)
}
#endif

#if defined(LUA_IMPL)
#if defined(__cplusplus)
extern "C" {
#endif

/* do not export internal symbols */
#undef LUAI_FUNC
#undef LUAI_DDEC
#undef LUAI_DDEF
#define LUAI_FUNC	static
#define LUAI_DDEC(def)	/* empty */
#define LUAI_DDEF	static

]]
for h in ("lapi lcode lctype ldebug ldo lfunc lgc llex lopcodes lparser lstring ltable lundump \
           lvm ljit"):gmatch("%a+") do include(h .. ".h") end
for name in read("onelua.c"):gmatch('\n#include "(%w+%.c)"') do
  if name ~= "ltests.c" and name ~= "lua.c" and name ~= "luac.c" then source(name) end
end
w("\n#if defined(LUA_USE_JIT)\n")
for name in ("ljit.c ljit_v.c ljit_r_arith.c ljit_r_call.c ljit_r_cmp.c ljit_r_lib.c \
              ljit_r_load.c ljit_r_mm.c ljit_r_t2.c ljit_r_table.c"):gmatch("%S+") do
  -- (the helpers that must end in a tail call, see the makefile)
  local tails = name:find("_call") or name:find("_mm") or name:find("_table")
  if tails then
    w('#if __GNUC__ < 15\n#pragma GCC push_options\n#pragma GCC optimize ("O3")\n#endif\n')
  end
  source(name)
  if tails then w("#if __GNUC__ < 15\n#pragma GCC pop_options\n#endif\n") end
end
w("#endif\n\n#if defined(LUA_USE_LRPALLOC)\n")
source("lrpalloc.c")
w("#endif\n\n#if defined(LUA_MAKE_LUA)\n")
source("lua.c")
w[[
#endif

#if defined(__cplusplus)
}
#endif
#if defined(__GNUC__)
#if !defined(__clang__)
#pragma GCC pop_options
#endif
#pragma GCC diagnostic pop
#endif
#endif  /* LUA_IMPL */
]]

local f = assert(io.open(arg[1], "wb"))
f:write(table.concat(out))
assert(f:close())
