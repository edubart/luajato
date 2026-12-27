--[[
** $Id: miniqlua.lua $
** Writes QLua as a single file, for programs that embed it
** See Copyright Notice in lua.h
**
** usage: lua_boot miniqlua.lua miniqlua.h
** ('make miniqlua.h')
**
** The file is 'onelua.c' plus the JIT and its stencils, as C functions that the
** running JIT copies (ljit_gen.h), so its user needs no build step.  Where the
** JIT does not work the file is the plain interpreter.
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

-- without comments (but the license), a third of the file
local function strip (s)
  local t, pos = {}, 1
  while true do
    local i = s:find("[\"'/]", pos)
    if not i then break end
    local c, e, keep = s:sub(i, i), i, true
    if c ~= "/" then  -- to the end of the string or character
      e = i + 1
      while s:sub(e, e) ~= c do e = e + (s:sub(e, e) == "\\" and 2 or 1) end
    elseif s:sub(i + 1, i + 1) == "*" then
      _, e = s:find("*/", i + 2, true)
      keep = s:find("Permission is hereby granted", i, true)
      keep = keep and keep < e or
             s:sub(i, e):lower():find("fall%s*through")  -- (the compiler reads it)
    end
    t[#t + 1] = s:sub(pos, keep and e or i - 1) .. (keep and "" or " ")
    pos = e + 1
  end
  t[#t + 1] = s:sub(pos)
  -- (an empty line may end a macro)
  return (table.concat(t):gsub("[ \t]+\n", "\n"):gsub("([^\\\n])\n\n+", "%1\n"))
end

local JITC <const> = {}  -- the JIT's C files, without the stencils
for name in ("ljit ljit_v ljit_r_arith ljit_r_call ljit_r_cmp ljit_r_lib ljit_r_load ljit_r_mm \
              ljit_r_t2 ljit_r_table"):gmatch("%S+") do JITC[#JITC + 1] = name .. ".c" end
for name in read("ljit_v.c"):gmatch('\n#include "(ljit_v_%w+%.c)"') do
  if name ~= "ljit_v_test.c" then JITC[#JITC + 1] = name end  -- (for test builds)
end

local out = {}
local function w (s) out[#out + 1] = s end

-- what stands for ljit_stencils.h: the holes, their marks (ljit_gen.h), and numbers for
-- the stencils that the C code names
local stencils
do
  local t, holes, marks, i = {}, {}, {}, 0
  local gen = read("ljitgen.lua"):match("\nlocal HOLES = {\n(.-)\n}\n")
  for h in gen:gmatch('{ "([%w_]+)"') do
    holes[#holes + 1] = "  JIT_HOLE_" .. h .. ",\n"
    marks[#marks + 1] = string.format('  ".globl _JIT_%s\\n.hidden _JIT_%s\\n_JIT_%s = 1b + %d\\n"\n',
                                      h, h, h, i * 256 + 128)
    i = i + 1
  end
  local seen, list = {}, {}
  for _, f in ipairs(JITC) do
    for n in read(f):gsub("/%*.-%*/", ""):gmatch("JIT_ST_([%w_]+)") do
      if not seen[n] and n ~= "NONE" and n ~= "LIST" and n ~= "n__k0" and n ~= "n__k1" then
        seen[n] = true; list[#list + 1] = n
      end
    end
  end
  -- (those that ljit_r_cmp.c makes)
  for n in read("ljit_r_cmp.c"):gmatch("CMP%((%u+)%)") do
    for _, k in ipairs{"__k0", "__k1"} do
      if not seen[n .. k] then seen[n .. k] = true; list[#list + 1] = n .. k end
    end
  end
  for k = #list, 1, -1 do if list[k]:find("^__") or list[k]:find("_$") then table.remove(list, k) end end
  stencils = "enum {\n" .. table.concat(holes) .. "  JIT_NHOLES\n};\n" ..
    "#if !defined(LUA_IMPL_PART) || LUA_IMPL_PART == 1\n__asm__(\n" ..
    '  ".pushsection ljit_marks, \\"a\\"\\n.balign 16\\n1:\\n.skip ' .. i * 256 .. '\\n"\n' ..
    table.concat(marks) .. '  ".popsection\\n");\n#endif\n' ..
    "enum {\n  JIT_ST_" .. table.concat(list, ",\n  JIT_ST_") .. "\n};\n#define JIT_ST_LIST  \\\n  \"" ..
    table.concat(list, "\",  \\\n  \"") .. "\"\n#define JIT_MAXSTENCILS\t16384\n"
end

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

local PUBLIC <const> = { luaconf = true, lua = true, lauxlib = true, lualib = true }
local public  -- in one of these headers, which keep their comments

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
      macros, public = nil, PUBLIC[base]
      expand(once or s)
      public = nil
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
  if not public then s = strip(s) end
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
** and compile that file with optimization (-O2 or -O3).  That takes about a
** minute: the pieces of machine code that the JIT copies are 11,000 functions
** of the file.  Two C files compile at the same time, and run a little faster:
** both as above, one with '#define LUA_IMPL_PART 1' before it, the other with
** '#define LUA_IMPL_PART 2'.
**
** With GCC 16 the stencils reserve registers in their whole C file, rbp too:
** other code there may not compile (alloca, arrays of variable size at -O0).
**
** The JIT needs GCC 14 or later on x86-64 Linux.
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
w[[
#if !defined(LUA_NO_JIT) && !defined(LUA_32BITS) && !defined(__cplusplus) &&  \
    !defined(__clang__) && __GNUC__ >= 14 && defined(__x86_64__) && defined(__linux__)
#if !defined(LUA_USE_JIT)
#define LUA_USE_JIT
#endif
#define JIT_INFILE
#elif defined(LUA_USE_JIT)
#error "miniqlua.h has no JIT for this compiler and machine"
#endif

#if defined(JIT_INFILE)
#pragma GCC system_header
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
#if defined(JIT_INFILE)
/* (stencils have rbp for a value) */
#pragma GCC optimize ("omit-frame-pointer")
#if !defined(__OPTIMIZE__)
#pragma GCC optimize ("O2")
#endif
#if defined(__AVX__) || defined(__SSE3__)
#pragma GCC target ("arch=x86-64")
#endif
#endif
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
#if !defined(LUA_IMPL_PART) || LUA_IMPL_PART == 1
#define ljit_c
#endif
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

#if !defined(LUA_IMPL_PART)
/* do not export internal symbols */
#undef LUAI_FUNC
#undef LUAI_DDEC
#undef LUAI_DDEF
#define LUAI_FUNC	static
#define LUAI_DDEC(def)	/* empty */
#define LUAI_DDEF	static
#endif

]]
for h in ("lapi lcode lctype ldebug ldo lfunc lgc llex lopcodes lparser lstring ltable lundump \
           lvm ljit"):gmatch("%a+") do include(h .. ".h") end
w("#if defined(LUA_USE_JIT)\n")
for h in ("hash emit t2 stencils"):gmatch("%w+") do include("ljit_" .. h .. ".h") end
w("#endif\n\n#if !defined(LUA_IMPL_PART) || LUA_IMPL_PART == 1\n")
for name in read("onelua.c"):gmatch('\n#include "(%w+%.c)"') do
  if name ~= "ltests.c" and name ~= "lua.c" and name ~= "luac.c" then source(name) end
end
w("\n#if defined(LUA_USE_JIT)\n")
for i = 1, 10 do
  local name = JITC[i]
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
w("#endif\n#endif  /* part 1 */\n\n#if defined(LUA_USE_JIT) && (!defined(LUA_IMPL_PART) || LUA_IMPL_PART == 2)\n")
w[[
#undef ljit_c
#undef ljit_x86_64_h
#define ljit_stencil_h
#pragma GCC push_options
#pragma GCC optimize ("O2", "no-jump-tables", "fp-contract=off", "no-stack-clash-protection",  \
  "no-exceptions", "no-strict-aliasing", "no-tree-vectorize", "no-math-errno",  \
  "align-functions=1", "align-loops=1", "align-jumps=1", "align-labels=1", "no-ipa-icf",  \
  "live-range-shrinkage", "no-crossjumping", "no-reorder-blocks-and-partition", "no-inline",  \
  "no-ipa-ra", "omit-frame-pointer", "no-ivopts", "no-tree-slsr", "no-tree-reassoc")
]]
hmacros.ljit_stencil_h = nil
expand(read("ljit_x86_64.h"))
w("#undef ljit_stencil_h\n")
for name in ("arith call cmp core load loop table t2 tm"):gmatch("%S+") do
  source("ljit_s_" .. name .. ".c")
end
w("#pragma GCC pop_options\n")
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
#undef LUA_IMPL  /* (once) */
#endif
]]

local f = assert(io.open(arg[1], "wb"))
f:write(table.concat(out))
assert(f:close())
