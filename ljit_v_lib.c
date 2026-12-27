/*
** $Id: ljit_v_lib.c $
** The region compiler (ljit_v.h): library functions
** See Copyright Notice in lua.h
**
** One table says all about them.  A row is a function with arguments of some
** types.  The usual one gives one value by a stencil or a C function and has no
** other effect; to add one: a row, and its stencil.  Others have a function
** here that makes their values of other operations.
** A string is a pointer; it never changes.  What makes a string is a C function of
** values in slots above the frame (VO_FAST): it never runs the collector, which
** knows nothing of registers, and refuses where the collector has to run.
*/


/* log(x, b), as lmathlib.c computes it */
static lua_Number flogb (lua_Number x, lua_Number b) {
#if !defined(LUA_USE_C89)
  if (b == 2) return l_mathop(log2)(x);
#endif
  return b == 10 ? l_mathop(log10)(x) : l_mathop(log)(x) / l_mathop(log)(b);
}

/* (as lmathlib.c has it: GCC's own code gives other NaNs than the C library) */
static lua_Number ffmod (lua_Number x, lua_Number y) { return l_mathop(fmod)(x, y); }

static lua_Number fatan (lua_Number x) { return l_mathop(atan2)(x, 1); }

static lua_Number fpow (lua_Number x, lua_Number y) {
  return luai_numpow(NULL, x, y);
}


/*
** {======================================================
** The table
** =======================================================
*/

typedef void (*FltFn) (void);  /* a C function, whatever its type */

/* a call of a library function */
typedef struct VLibCall {
  int k, pc;  /* its row; its instruction */
  int to, want;  /* its results go to V->st.s[to] and on; how many (-1: all) */
  int n;
  VR fn, arg[8];
} VLibCall;

/* its result; or 0: they are in their slots, or it is refused ('why') */
typedef VR MakeFn (VC *V, const VLibCall *c);

/* the code of a VO_LIB or VO_LIBX: what is added to the name 'st' of its stencil, and where
   its values are */
enum {
  C_READ = 1,  /* a name as in ljit_v_ops.h */
  C_CHAR,    /* the same, but it may refuse, for now */
  C_UNARY,   /* _<r>, of r, to the register r of the result */
  C_BINARY,  /* _<r>_<b>, of r and b, to r, in any order; floats: in F7, to F7 (an integer of
                floats: to I5).  With more arguments: again with the next one */
  C_REM,     /* the same in this order, integers */
  C_ROUND,   /* _<r>_7, of F7, to r; it may refuse */
  C_STRINGS, /* _<floats to keep>, of two pointers in I5 and F7, to I5, maybe by 'f' */
  C_CALL,    /* _<floats to keep>, which calls 'f' of F7, and I5, to F7 */
  C_MOD      /* the same for x % y: 'f' does it if it has to */
};

typedef struct VLib {
  char lib;  /* m: math, s: string, t: table, b: the basic functions, r: math.random; 0: not
                called by a name */
  const char *name;
  const char *args;  /* their types.  i, f, s, t: integer, float, string, table; n: any
                        number; k: one whose type is known (all are made floats, if the
                        first one is one of these); #: a number or a string; *: any
                        value but an object, as it is, or one of which only a tag is known, at
                        run time; .: anything; o: also a table that is not made yet; w: also
                        one of which only a tag is known; +: more like the one before it.
                        (How argument j is read is said by the first row of a name) */
  unsigned char code, res;  /* C_*; type of the result */
  const char *st;
  FltFn f;
  MakeFn *make;  /* the function for others (NULL: 'voperation') */
  const char *gives;  /* of 'vresults': s: string, i: integer, n: number, .: of any type; ?: or
                         the first is nil, and so are all, and the last one may be there more often */
} VLib;

/* the operations */
#define OP_(c,r,s,fn)	.code = c, .res = r, .st = s, .f = (FltFn)(fn)
#define UNARY(r,s)	OP_(C_UNARY, r, s, 0)
#define BINARY(r,s)	OP_(C_BINARY, r, s, 0)
#define ROUND(s)	OP_(C_ROUND, TY_INT, s, 0)
#define READ(s)		OP_(C_READ, TY_INT, s, 0)
#define STRINGS(s,fn)	OP_(C_STRINGS, TY_BOOL, s, fn)
#define CALL1(fn)	OP_(C_CALL, TY_FLT, "t2_fcall1", fn)
#define CALL2(fn)	OP_(C_CALL, TY_FLT, "t2_vcall2_5", fn)
/* the others */
#define MAKE(fn)	.make = fn
/* the same, for a string: a place where a collection may run */
#define MAKESTR(fn)	.res = TY_STR, .make = fn
/* a string by a C function of ljit_r_lib.c: 'fn', or that of 'luaJ_fastlib' */
#define NEWSTR(fn)	MAKESTR(vnewstr), .f = (FltFn)(fn)
/* results as in 'gives', by the function itself or by 'fn' */
#define RESULTS(g,fn)	.make = vresults, .gives = g, .f = (FltFn)(fn)

static MakeFn vsame, vfloor, vdeg, vrad, vrem, vextreme, vmathtype, vrandom, vlenof, vonebyte,
  vtointeger, vbytes, vcharof, vsub, vnewstr, vresults, vtostring, vtype, vassert, vgetmeta,
  vsetmetatable, vfieldof, vunpack, vinsert, vremove, vmodf, vtonumber, vnonumber, vsizeof,
  vrawset, vchange, vnextof, vlistnext, vformat;

static const VLib vlib[] = {
  [VL_MOD] =    {0, "", "ff", OP_(C_MOD, TY_FLT, "t2_vcallm_5", luaJ_h_nummod)},
  [VL_POW] =    {0, "", "ff", CALL2(fpow)},
  [VL_TOI] =    {0, "", "f",  ROUND("t2_ftoi")},
  [VL_LTTAG] =  {0, "", "ff", BINARY(TY_INT, "t2_tless_5")},
  [VL_LEN] =    {0, "", "s",  READ("tm_vslen_%r_%a")},
  [VL_CHARS] =  {0, "", "s",  READ("tm_vsptr_%r_%a")},
  [VL_CHAR] =   {0, "", "i",  OP_(C_CHAR, TY_STR, "tm_vchar_%r_%a", 0)},
  [VL_EQ] =     {0, "", "ss", STRINGS("tm_vstreq_5", 0)},
  [VL_LESS] =   {0, "", "ss", STRINGS("tm_vstrfn_5", luaJ_f_strless)},
  [VL_TABEQ] =  {0, "", "tt", STRINGS("tm_vstrtab_5", 0)},
  [VL_HIDDEN] = {0, "", "tt", STRINGS("tm_vstrfn_5", luaJ_f_hidden)},
  [VL_JOIN] =   {0, "", "#+", NEWSTR(luaJ_f_concat)},
  /* how 'vresults' calls the function itself */
  [VL_CALL] =   {0, "", "",   .f = (FltFn)luaJ_f_call},
  [VL_CALLS] =  {0, "", "",   .f = (FltFn)luaJ_f_calls},
  [VL_FINDS] =  {0, "", "",   .f = (FltFn)luaJ_f_find},
  [VL_SURE] =   {0, "", "",   .f = (FltFn)luaJ_f_sure},

  [VL_FLOOR] =  {'m', "floor", "f",      ROUND("t2_ffloor"), MAKE(vfloor)},
  [VL_CEIL] =   {'m', "ceil", "f",       ROUND("t2_fceil")},
  [VL_IMIN] =   {'m', "min", "i+",       BINARY(TY_INT, "t2_imin")},
  [VL_FMIN] =   {'m', "min", "f+",       BINARY(TY_FLT, "t2_fmin")},
  [VL_FMAX] =   {'m', "max", "f+",       BINARY(TY_FLT, "t2_fmax")},
  {'m', "max", "i+",         BINARY(TY_INT, "t2_imax")},
  {'m', "min", "n+",         MAKE(vextreme)},
  {'m', "max", "n+",         MAKE(vextreme)},
  {'m', "floor", "i",        MAKE(vsame)},
  {'m', "ceil", "i",         MAKE(vsame)},
  {'m', "tointeger", "i",    MAKE(vsame)},
  {'m', "tointeger", "f",    OP_(C_ROUND, TY_INT, "t2_ftoi", luaJ_f_tointeger),
                             MAKE(vtointeger), .gives = "?i"},
  {'m', "ult", "ii",         OP_(C_REM, TY_BOOL, "t2_iult", 0)},
  {'m', "abs", "i",          UNARY(TY_INT, "t2_iabs")},
  {'m', "abs", "f",          UNARY(TY_FLT, "t2_fabs")},
  {'m', "sqrt", "n",         UNARY(TY_FLT, "t2_fsqrt")},
  {'m', "deg", "n",          MAKE(vdeg)},
  {'m', "rad", "n",          MAKE(vrad)},
  {'m', "exp", "n",          CALL1(exp)},
  {'m', "log", "n",          CALL1(log)},
  {'m', "log", "nn",         CALL2(flogb)},
  {'m', "sin", "n",          CALL1(sin)},
  {'m', "cos", "n",          CALL1(cos)},
  {'m', "tan", "n",          CALL1(tan)},
  {'m', "asin", "n",         CALL1(asin)},
  {'m', "acos", "n",         CALL1(acos)},
  {'m', "atan", "n",         CALL1(fatan)},
  {'m', "atan", "nn",        CALL2(atan2)},
  {'m', "fmod", "ii",        OP_(C_REM, TY_INT, "t2_irem", 0), MAKE(vrem)},
  {'m', "fmod", "kk",        OP_(C_CALL, TY_FLT, "t2_vcallf_5", ffmod)},
  {'m', "modf", "i",         MAKE(vmodf)},
  {'m', "modf", "f",         ROUND("t2_ftrunc"), MAKE(vmodf)},
  {'m', "type", "w",         MAKESTR(vmathtype)},
  {'r', "", "",              MAKE(vrandom)},
  {'r', "", "i",             MAKE(vrandom)},
  {'r', "", "ii",            MAKE(vrandom)},

  {'s', "len", "s",          MAKE(vlenof)},
  {'s', "byte", "s",         MAKE(vonebyte)},
  {'s', "byte", "si",        MAKE(vonebyte)},
  {'s', "byte", "sii",       MAKE(vbytes)},
  {'s', "char", "i",         MAKESTR(vcharof)},
  {'s', "char", "ii+",       NEWSTR(0)},
  {'s', "sub", "si",         MAKESTR(vsub)},
  {'s', "sub", "sii",        MAKESTR(vsub)},
  {'s', "rep", "si",         NEWSTR(0)},
  {'s', "rep", "sis",        NEWSTR(0)},
  {'s', "reverse", "s",      NEWSTR(0)},
  {'s', "lower", "s",        NEWSTR(0)},
  {'s', "upper", "s",        NEWSTR(0)},
  {'s', "format", "s*+",     .gives = "s", MAKE(vformat)},
  {'s', "format", "s.+",     RESULTS("s", 0)},
  {'s', "format", "s",       NEWSTR(0)},
  {'s', "find", "s.+",       RESULTS("?iis", 0)},
  {'s', "match", "s.+",      RESULTS("?s", 0)},
  {'s', "gsub", "s.+",       RESULTS("si", 0)},

  {'t', "concat", "t",       RESULTS("s", 0)},
  {'t', "concat", "t.+",     RESULTS("s", 0)},
  {'t', "unpack", "t",       .f = (FltFn)luaJ_f_copylist, MAKE(vunpack)},
  {'t', "unpack", "ti",      MAKE(vunpack)},
  {'t', "unpack", "tii",     MAKE(vunpack)},
  {'t', "insert", "t.",      MAKE(vinsert)},
  {'t', "insert", "ti.",     MAKE(vchange)},
  {'t', "remove", "t",       MAKE(vremove)},
  {'t', "remove", "ti",      MAKE(vchange)},
  {'t', "move", "tiii",      MAKE(vchange)},
  {'t', "move", "tiiit",     MAKE(vchange)},

  {'b', "tonumber", "*",     .gives = "?n", .f = (FltFn)luaJ_f_tonumber, MAKE(vtonumber)},
  {'b', "tonumber", ".",     MAKE(vnonumber)},
  {'b', "tonumber", "si",    RESULTS("?i", 0)},
  {'b', "tostring", "*",     MAKESTR(vtostring)},
  {'b', "next", "t*",        MAKE(vnextof)},
  {'b', "(ipairs)", "ti",    MAKE(vlistnext)},
  {'b', "next", "t",         RESULTS("?..", luaJ_f_next)},
  {'b', "type", "w",         MAKESTR(vtype)},
  {'b', "assert", ".+",      MAKE(vassert)},
  {'b', "rawlen", "s",       MAKE(vlenof)},
  {'b', "getmetatable", "w", MAKE(vgetmeta)},
  {'b', "setmetatable", "oo", MAKE(vsetmetatable)},
  {'b', "rawlen", "t",       MAKE(vsizeof)},
  {'b', "rawget", "t.",      MAKE(vfieldof)},
  {'b', "rawset", "t..",     MAKE(vrawset)},
};

#define NVLIB	((int)(sizeof(vlib) / sizeof(vlib[0])))

/* the function of row 'k' of values in slots */
static JitLibFn vlibfast (int k) {
  const VLib *f = &vlib[k];
  return f->f ? (JitLibFn)f->f : luaJ_fastlib(f->lib, f->name);
}

/* is 'r' an argument of type 't'? */
static int visarg (const VC *V, VR r, char t) {
  int ty = VI(r)->ty, known = (ty == TY_INT || ty == TY_FLT);
  switch (t) {
    case 'i': return ty == TY_INT;
    case 'f': return ty == TY_FLT;
    case 's': return ty == TY_STR;
    case 't': return ty == TY_TAB;
    case 'n': return ISNUM(r);
    case 'k': return known;
    case '#': return ISNUM(r) || ty == TY_STR;
    case '*': return ISNUM(r) || ty == TY_STR || ty == TY_BOOL || VMAYNIL(r);
    default: return 1;
  }
}

/* does row 'k' take these arguments? */
static int vlibfits (const VC *V, int k, const VR *arg, int n) {
  const char *t = vlib[k].args;
  int j;
  for (j = 0; j < n; j++) {
    if (*t == '\0' || !visarg(V, arg[j], *t)) return 0;
    if (t[1] != '+') t++;
  }
  return *t == '\0' || (t[1] == '+' && n > t - vlib[k].args);
}

/* the letter for argument 'j' in row 'k' */
static char vletter (int k, int j) {
  const char *t = vlib[k].args;
  for (; j > 0 && t[0] != '\0' && t[1] != '+'; j--) t++;
  return *t;
}

/* the first row of this name that takes them (n < 0: any row), or 0 */
static int vrow (const VC *V, char lib, const char *name, const VR *arg, int n) {
  int k;
  for (k = VL_NAMED; k < NVLIB; k++)
    if (vlib[k].lib == lib && strcmp(vlib[k].name, name) == 0 &&
        (n < 0 || vlibfits(V, k, arg, n))) return k;
  return 0;
}

/* }====================================================== */


/*
** {======================================================
** Numbers
** =======================================================
*/

/* the usual function: its own operation */
static VR voperation (VC *V, const VLibCall *c) {
  const VLib *f = &vlib[c->k];
  int flt = (f->args[0] == 'n' || f->args[0] == 'k'), j;
  VR x = flt ? vtoflt(V, c->arg[0]) : c->arg[0];
  if (c->n == 1 && f->code != C_BINARY)
    return PURE(f->code == C_ROUND ? VO_LIBX : VO_LIB, f->res, x, 0, c->k);
  for (j = 1; j < c->n; j++)
    x = PURE(VO_LIB, f->res, x, flt ? vtoflt(V, c->arg[j]) : c->arg[j], c->k);
  return x;
}

/* the results of the call go to 'n' slots, where all are wanted */
static int vallopen (VC *V, const VLibCall *c, int n) {
  if (c->to + n == 0 && !luaJ_mutated("t2.val.noneopen"))
    return fail(V->R, "v:list");  /* ('open' 0: none are open) */
  V->st.open = (VR)(c->to + n);
  return vtop(V, c->to + n);
}

/* the 'n' results of a call */
static VR vresult (VC *V, const VLibCall *c, const VR *r, int n) {
  int want = c->want < 0 ? n : c->want, j;
  if (V->R->why || (c->want < 0 && !vallopen(V, c, want))) return 0;
  for (j = 0; j < want; j++)
    V->st.s[c->to + j] = j < n ? r[j] : vconstbits(V, TY_NIL, 0);
  return 0;
}

static VR vsame (VC *V, const VLibCall *c) { UNUSED(V); return c->arg[0]; }

static VR vdeg (VC *V, const VLibCall *c) {
  return varith(V, VO_MUL, vtoflt(V, c->arg[0]), vconstflt(V, 180.0 / MATH_PI));
}
static VR vrad (VC *V, const VLibCall *c) {
  return varith(V, VO_MUL, vtoflt(V, c->arg[0]), vconstflt(V, MATH_PI / 180.0));
}

/* math.modf: the integer part, and the rest as a float */
static VR vmodf (VC *V, const VLibCall *c) {
  VR x = c->arg[0], r[2];
  r[0] = x; r[1] = vconstflt(V, 0);
  if (VISFLT(x)) {  /* (the rest of -0.0 is 0.0) */
    r[0] = voperation(V, c);
    r[1] = varith(V, VO_ADD, varith(V, VO_SUB, x, vtoflt(V, r[0])), r[1]);
  }
  return vresult(V, c, r, 2);
}

static VR vrem (VC *V, const VLibCall *c) {
  VR y = c->arg[1];
  if (!ISK(y)) PURE(VO_NZ, 0, y, 0, 0);
  else if (l_castS2U(KINT(y)) + 1u <= 1u) return (VR)fail(V->R, "v:divisor");
  return voperation(V, c);
}

/* floor(x), where 'x' is the quotient of two integers that are the same as floats:
   an integer division (the float is too near to an integer above it only for larger
   ones) */
static VR vfloor (VC *V, const VLibCall *c) {
  const TRFact *f = vfact(V, VF->code + V->pc);
  const VIns *i = VI(c->arg[0]), *b = VI(i->b);
  VR y, a;
  lua_Integer n;
  if (i->op != VO_DIV || VI(i->a)->op != VO_I2F || (f && (f->failed & FAILED_OTHER)))
    return voperation(V, c);
  a = VI(i->a)->a;
  if (b->op == VO_K && lua_numbertointeger(knum(V, i->b), &n) && n > 0 && fitsf(n) &&
      cast_num(n) == knum(V, i->b)) y = vconstint(V, n);
  else if (b->op == VO_I2F) PURE(VO_FIT, TY_INT, y = b->a, 0, 0);
  else return voperation(V, c);
  if (!luaJ_mutated("t2.val.floordiv")) PURE(VO_FIT, TY_INT, a, 0, 0);
  return vintarith(V, VO_IDIV, a, y);
}

/* math.max or math.min of integers and floats: a float, and the tag of the one that it is */
static VR vextreme (VC *V, const VLibCall *c) {
  int max = (vlib[c->k].name[1] == 'a'), j;
  VR ta, tb, a = vfloatof(V, c->arg[0], &V->st, V->pc, &ta);
  for (j = 1; j < c->n && V->R->why == NULL; j++) {
    VR b = vfloatof(V, c->arg[j], &V->st, V->pc, &tb), t;
    if (V->R->why) break;
    if (ta != tb) {
      t = PURE(VO_LIB, TY_INT, max ? a : b, max ? b : a, VL_LTTAG);  /* (it is 'b') */
      tb = vintarith(V, VO_BXOR, ta, tb);
      if (!ISK(tb)) t = vintarith(V, VO_BAND, t, tb);
      ta = vintarith(V, VO_BXOR, ta, t);
    }
    a = PURE(VO_LIB, TY_FLT, a, b, max ? VL_FMAX : VL_FMIN);
  }
  return V->R->why ? 0 : ISK(ta) ? a : PURE(VO_NUM, TY_MIX, a, ta, 0);
}

/* math.random of these integers */
static VR vrandom (VC *V, const VLibCall *c) {
  VR f, st, lo, up;
#if defined(LUA_RAND32)  /* (its state is another one then) */
  return (VR)fail(V->R, "v:random");
#endif
  f = PURE(VO_PTR, TY_INT, c->fn, 0, (int)offsetof(CClosure, f));
  st = PUREG(VO_PTR, TY_TAB, c->fn, 0, (int)offsetof(CClosure, upvalue),
             PURE(VO_IS, 0, f, vconstint(V, (lua_Integer)ADDR(luaJ_libfn('r', ""))), 0));
  if (c->n == 0) return veffect(V, VO_RAND, TY_FLT, st, 0, 0, 0);
  lo = c->n == 1 ? vconstint(V, 1) : c->arg[0]; up = c->arg[c->n - 1];
  if (ISK(lo) && ISK(up) && KINT(lo) > KINT(up))  /* (0 has a sense, too) */
    return (VR)fail(V->R, "v:random");
  if (!ISK(lo) || !ISK(up)) PURE(VO_GE, 0, up, lo, 0);
  return vintarith(V, VO_ADD,
                 veffect(V, VO_RAND, TY_INT, st, vintarith(V, VO_SUB, up, lo), 0, 0), lo);
}

/* x ^ y */
static VR vpow (VC *V, VR x, VR y) {
  if (!ISNUM(x) || !ISNUM(y)) { V->R->why = "v:operand"; return 1; }
  x = vtoflt(V, x); y = vtoflt(V, y);
  if (ISK(y) && knum(V, y) == 2) return varith(V, VO_MUL, x, x);
  if (ISK(x) && ISK(y)) return vconstflt(V, fpow(knum(V, x), knum(V, y)));
  return PURE(VO_LIB, TY_FLT, x, y, VL_POW);
}

/* }====================================================== */


/*
** {======================================================
** Strings
** =======================================================
*/

static VR vstrlen (VC *V, VR s) {
  if (ISK(s)) return vconstint(V, (lua_Integer)tsslen((TString *)V->example[s]));
  return PURE(VO_LIB, TY_INT, s, 0, VL_LEN);
}
static VR vlenof (VC *V, const VLibCall *c) { return vstrlen(V, c->arg[0]); }

/* 'i' + 'k' is not negative and less than 'n': the guard of what depends on that */
static VR vbelow (VC *V, VR i, int k, VR n) {
  if (!ISK(i)) return PURE(VO_BELOW, 0, i, n, k);
  if (!ISK(n)) return PURE(VO_BELOW, 0, vconstint(V, KINT(i) + k), n, 0);
  if (l_castS2U(KINT(i)) + (lua_Unsigned)k >= l_castS2U(KINT(n))) V->R->why = "v:range";
  return 0;
}

/* is that the string that s:sub(i, j) made? */
#define VISSUB(i)	((i)->op == VO_FAST && vlib[(i)->k & 0xff].make == vsub)

/* The byte at 'k' > 0 of string 'x', if 's:sub(i, i + some)' or 's:sub(i)' made that here:
   it is one of 's'.  Then nothing may need 'x', which these checks' exit makes again.  Or 0 */
static VR vbyte (VC *V, VR s, VR i);
static VR vbyteofsub (VC *V, VR x, lua_Integer k) {
  VIns s = *VI(x);
  VR r = s.next, now = V->st.snap;
  const TRFact *f;
  lua_Integer from, to;
  if (!VISSUB(&s) || s.block != V->st.block) return 0;
  f = vfact(V, V->frames[V->snaps[s.exit].frame].code + V->snaps[s.exit].pc);
  if (f && (f->failed & FAILED_OTHER)) return 0;
  while (r && !VISEFF(VI(r)->op) && VI(r)->op < VO_PUT) r = VI(r)->next;
  if (r && !luaJ_mutated("t2.val.subeffect")) return 0;  /* (it would be done twice) */
  if (s.c != vconstint(V, -1)) {
    if (vbase(V, s.b, &from) != vbase(V, s.c, &to)) return 0;
    to = intop(-, to, from);  /* (more of them could make 'i' + 'to' negative) */
    if ((to < k - 1 || to > INT_MAX) && !luaJ_mutated("t2.val.subend")) return 0;
  }
  V->st.snap = s.exit;
  if (!luaJ_mutated("t2.val.substart")) PURE(VO_GE, 0, s.b, vconstint(V, 1), 0);
  r = vbyte(V, s.a, vaddk(V, s.b, k - 1));
  V->st.snap = now;
  return r;
}

/* the byte of string 's' at index 'i' */
static VR vbyte (VC *V, VR s, VR i) {
  VR len, p, guard;
  lua_Integer k;
  if (ISK(i) && KINT(i) > 0 && (p = vbyteofsub(V, s, KINT(i))) != 0) return p;
  len = vstrlen(V, s);
  if (ISK(i) && KINT(i) < 0) i = varith(V, VO_ADD, len, i);
  else i = vaddk(V, i, -1);
  i = vbase(V, i, &k);
  if (k != (int)k || i == 0) {
    if (k < 0 || k > 1000000) { V->R->why = "v:byte"; return 1; }
    i = vconstint(V, k); k = 0;
  }
  guard = vbelow(V, i, (int)k, len);
  p = PUREG(VO_LIB, TY_INT, s, 0, VL_CHARS, guard);
  return PUREG(VO_BYTE, TY_INT, p, i, (int)k, guard);
}

/* the same where the string was too short once: maybe nil.  The byte after the last is
   there, too, and is taken for all that lie behind it */
static VR vbyteopt (VC *V, const VLibCall *c, VR i) {
  const TRFact *f = vfact(V, VF->code + V->pc);
  VR s = c->arg[0], len = vstrlen(V, s), p, is;
  if (f == NULL || !(f->failed & FAILED_OTHER) || c->want < 0)
    return vbyte(V, s, i);  /* (if all results are wanted, it would give none) */
  i = ISK(i) && KINT(i) < 0 ? varith(V, VO_ADD, len, i) : vaddk(V, i, -1);
  PURE(VO_GE, 0, i, vconstint(V, 0), 0);
  i = PURE(VO_LIB, TY_INT, i, len, VL_IMIN);
  is = PURE(VO_LIB, TY_INT, vintarith(V, VO_SUB, len, i), vconstint(V, 1), VL_IMIN);
  p = PURE(VO_LIB, TY_INT, s, 0, VL_CHARS);
  p = PURE(VO_BYTE, TY_INT, p, i, 0);
  return append(V, VO_OPT, TY_OPT, p, is, 0, 0, V->st.block);
}
static VR vonebyte (VC *V, const VLibCall *c) {
  return vbyteopt(V, c, c->n > 1 ? c->arg[1] : vconstint(V, 1));
}

/* s:byte(i, i + some) */
static VR vbytes (VC *V, const VLibCall *c) {
  lua_Integer x, y;
  VR u = vbase(V, c->arg[1], &x), v = vbase(V, c->arg[2], &y);
  lua_Unsigned n = l_castS2U(y) - l_castS2U(x) + 1;
  int want = c->want, j;
  if (want < 0 && n - 1 < 8 && vallopen(V, c, (int)n)) want = (int)n;
  if (u != v || (u == 0 && (x < 1 || y < 1)) || want < 1 || want > 8 || n < (unsigned)want ||
      n > 100)  /* (too many are an error) */
    return (VR)fail(V->R, "v:arguments");
  for (j = 0; j < want; j++) V->st.s[c->to + j] = vbyteopt(V, c, vaddk(V, c->arg[1], j));
  return 0;
}

static VR vcharof (VC *V, const VLibCall *c) {
  vbelow(V, c->arg[0], 0, vconstint(V, 256));
  return PURE(VO_LIBX, TY_STR, c->arg[0], 0, VL_CHAR);
}

/* a string by row 'k' of 'n' values */
static VR vfaststr (VC *V, int k, const VR *args, int n) {
  int j = (n - 1) / 3 * 3, i;
  VR arg[10] = {0}, a, b, c, r;
  for (i = 0; i < n; i++) arg[i] = VPAIR(args[i]) ? vways(V, args[i]) : args[i];
  a = arg[j]; b = arg[j + 1]; c = arg[j + 2];
  if (n > V->nargs) V->nargs = n;
  k |= n << 8;
  if (n <= 3) {
    int old = V->nir;  /* (memory: the locale; metatables of strings and numbers) */
    r = vemit(V, VO_FAST, TY_STR, a, b, c, k, VK_WORLD, 0);
    if (r < old || VI(r)->block != V->st.block)  /* it is not made here (VO_LITTER) */
      append(V, VO_NOP, 0, 0, 0, 0, 1, V->st.block);
    return r;
  }
  if (V->R->why) return 1;
  vsnapnow(V);
  for (i = 0; i < j; i += 3)
    append(V, VO_ARG, 0, arg[i], arg[i + 1], arg[i + 2], i, V->st.block);
  r = append(V, VO_FAST, TY_STR, a, b, c, k, V->st.block);
  VI(r)->exit = V->st.snap;
  return r;
}
static VR vnewstr (VC *V, const VLibCall *c) { return vfaststr(V, c->k, c->arg, c->n); }

static VR vsub (VC *V, const VLibCall *c) {
  VR a[3] = {c->arg[0], c->arg[1], c->n > 2 ? c->arg[2] : vconstint(V, -1)};
  if (a[1] == a[2] && c->n > 2)
    return PURE(VO_LIBX, TY_STR, vbyte(V, a[0], a[1]), 0, VL_CHAR);
  return vfaststr(V, c->k, a, 3);
}

/* the 'n' values from slot 'a' on, joined */
static VR vconcat (VC *V, int a, int n) {
  VR arg[8];
  int j;
  if (n > 8) { V->R->why = "v:arguments"; return 1; }
  for (j = 0; j < n; j++) { arg[j] = RD(a + j); VDECIDED(arg[j]); }
  if (V->R->why) return 1;
  if (!vlibfits(V, VL_JOIN, arg, n)) { V->R->why = "v:concat"; return 1; }
  return vfaststr(V, VL_JOIN, arg, n);
}

/* a string that compiled code knows, by its number */
#define VNAME(V,nm)	vkname(V, luaJ_name((V)->R->L, nm))

/* that with the number 'nm' + 'i' */
static VR vnameat (VC *V, int nm, VR i) {  /* (upwards: b is not used) */
  return vemit(V, VO_LOAD, TY_STR, vconstint(V, (lua_Integer)ADDR(&luaJ_name(V->R->L, nm))), i, i,
               0, -1, 0);
}

/* the metatable of all values of basic type 't', which has to be the same */
static VR vmetaof (VC *V, int t) {
  Table **p = &G(V->R->L)->mt[t], *mt = *p;
  VR r = WORLD(VO_PTR, TY_TAB, vconstint(V, (lua_Integer)ADDR(p)), 0, 0);
  V->example[r] = mt;
  WORLD(VO_IS, 0, r, vconstbits(V, TY_TAB, ADDR(mt)), 0);
  return r;
}

/* method 'key' of strings */
static VR vstrself (VC *V, const TString *key) {
  global_State *g = G(V->R->L);
  if (g->mt[LUA_TSTRING] == NULL) { V->R->why = "v:method"; return 1; }
  return vnamed(V, vnamed(V, vmetaof(V, LUA_TSTRING), g->tmname[TM_INDEX], 0, 0), key, 0, 0);
}

static VR vtostring (VC *V, const VLibCall *c) {
  VR x = c->arg[0], m;
  int isbool = (VI(x)->ty == TY_BOOL), id = 0;
  Table *mt = G(V->R->L)->mt[isbool ? LUA_TBOOLEAN : LUA_TSTRING];
  if (isbool ? mt != NULL : VI(x)->ty != TY_STR || mt == NULL || (id = luaJ_givelid(V->R->L, mt)) == 0 ||
       luaJ_lidlacks(V->R->L, mt, luaJ_name(V->R->L, NM_TOSTRING)) != id)
    return vnewstr(V, c);  /* (it may be there with nil: another value is no other layout) */
  m = vmetaof(V, isbool ? LUA_TBOOLEAN : LUA_TSTRING);
  if (isbool) return vnameat(V, NM_FALSE, PURE(VO_NEG, TY_INT, x, 0, 0));
  WORLD(VO_LID, 0, m, 0, id);
  return x;
}

/* tonumber of what is no number, and of what may be one */
static VR vnonumber (VC *V, const VLibCall *c) {
  UNUSED(c);
  return vconstbits(V, TY_NIL, 0);
}
static VR vtonumber (VC *V, const VLibCall *c) {
  VR x = c->arg[0];
  int ty = VI(x)->ty;
  if (ty == TY_STR || ty == TY_WAYS) return vresults(V, c);
  return ISNUM(x) || (ty == TY_OPT && VI(VI(x)->a)->ty != TY_TAB) ? x : vnonumber(V, c);
}

/* string.format: by the library where 'f_format' knows no such conversion (%q, %c) */
static VR vformat (VC *V, const VLibCall *c) {
  VR f = c->arg[0];
  const char *s = ISK(f) ? getstr((TString *)V->example[f]) : "";
  while ((s = strchr(s, '%')) != NULL) {
    s += 1 + strspn(s + 1, "-0123456789.");
    if (*s == '\0' || strchr("%sdxfg", *s) == NULL) return vresults(V, c);
    s++;
  }
  return vnewstr(V, c);
}

static VR vtype (VC *V, const VLibCall *c) {
  VR x = c->arg[0];
  int ty = VI(x)->ty;
  if (ty == TY_WAYS)
    return vnameat(V, 0, vintarith(V, VO_BAND, PURE(VO_TMPI, TY_INT, x, 0, 0), vconstint(V, 15)));
  return VNAME(V, novariant(ty == TY_BOOL ? LUA_VFALSE : ty == TY_NIL ? LUA_VNIL :
                            ISNUM(x) ? LUA_VNUMFLT : VISOBJ(x) ? ctb(LUA_VTABLE) : vtags[ty]));
}

static VR vmathtype (VC *V, const VLibCall *c) {
  VR x = c->arg[0], tag = VI(x)->ty == TY_MIX ? VI(x)->b : 0;
  if (VI(x)->ty == TY_WAYS) {  /* a number, unless that failed */
    if (vfact(V, VF->code + V->pc)) return (VR)fail(V->R, "v:failed");
    tag = PURE(VO_TMPI, TY_INT, x, 0, 0);
    x = vintarith(V, VO_BAND, tag, vconstint(V, 15));
    if (!luaJ_mutated("t2.val.mathtype")) PURE(VO_IS, TY_INT, x, vconstint(V, LUA_TNUMBER), 0);
  }
  if (tag) return vnameat(V, NM_INTEGER, vintarith(V, VO_BAND,
                                                   vintarith(V, VO_SHR, tag, vconstint(V, 4)),
                                                   vconstint(V, 1)));
  return ISNUM(x) ? VNAME(V, VI(x)->ty == TY_INT ? NM_INTEGER : NM_FLOAT)
                  : vconstbits(V, TY_NIL, 0);
}

/* math.tointeger of a float that is one; or, when that failed, nil otherwise */
static VR vtointeger (VC *V, const VLibCall *c) {
  return (vfact(V, VF->code + V->pc) ? vresults : voperation)(V, c);
}

/* the MOVEs from 'pc' to 'end' */
static void vmoved (VC *V, int pc, int end) {
  for (; pc < end; pc++)  /* (a value that is still in its slot is read) */
    V->st.s[VF->off + GETARG_A(VF->code[pc])] = RDSLOT(VF->off + GETARG_B(VF->code[pc]));
}

/* is 'p' a pattern with which string.match has one result? */
static int vonecap (const VC *V, VR p) {
  const char *s, *e, *c;
  size_t l;
  if (!ISK(p) || VI(p)->ty != TY_STR) return 0;
  s = getlstr((TString *)V->example[p], l); e = s + l;
  c = (const char *)memchr(s, '(', l);
  return c == NULL || memchr(c + 1, '(', cast_sizet(e - c) - 1) == NULL;
}

/* how the function itself is called: with only strings, numbers and the like no argument is
   looked at.  string.find has a way without a call for plain text (not for other patterns),
   and one without a protected call for patterns that cannot fail */
static int vcallrow (const VC *V, const VLibCall *c) {
  const VR *a = c->arg;
  int j, isfind = strcmp(vlib[c->k].name, "find") == 0;
  for (j = 0; j < c->n; j++) {
    int ty = VI(a[j])->ty;
    if (ty != TY_STR && (ISPTR(ty) || ty > TY_NIL)) return VL_CALL;
  }
  if (vlib[c->k].lib == 'b')  /* (tonumber: a base out of range is an error) */
    return ISK(a[1]) && KINT(a[1]) >= 2 && KINT(a[1]) <= 36 ? VL_SURE : VL_CALLS;
  if (!isfind) return VL_CALLS;
  if (c->n < 2 || c->n > 3 || !ISK(a[1]) || VI(a[1])->ty != TY_STR ||
      luaJ_istext((TString *)V->example[a[1]])) return VL_FINDS;
  return VI(a[0])->ty == TY_STR && (c->n < 3 || VI(a[2])->ty == TY_INT) &&
         luaJ_issure((TString *)V->example[a[1]]) ? VL_SURE : VL_CALLS;
}

/* a call with the results 'gives', in the slots of a VO_FAST.  A way of its own begins when
   there is none and a test follows */
static VR vresults (VC *V, const VLibCall *c) {
  const VLib *f = &vlib[c->k];
  const char *t = f->gives + (*f->gives == '?');
  int own = (f->f != NULL), opt = (t != f->gives), to = c->to, want = c->want, n = c->n;
  int nr = !own && opt ? 0 : (int)strlen(t);  /* it gives as many (0: ?) */
  int j, k, fork, at = to, test = c->pc + 1;
  Instruction next;
  VR a[10], r, sn;
  const TRFact *b = vfact(V, VF->code + c->pc);
  int any = *t == '.' || (b && (b->failed & FAILED_TYPE)), saw;
  for (j = 0; j < n; j++) {  /* a number of either type has no slot of its own */
    int ty = VI(c->arg[j])->ty;
    if (ty == TY_MIX || (ty >= TY_FN && ty <= TY_CCL)) return (VR)fail(V->R, "v:arguments");
  }                          /* (and what may call a function is refused) */
  if (want < 0) {  /* (how many is known only of some) */
    if (*t == '.' || (nr == 0 && (t[1] != '\0' || n < 2 || !vonecap(V, c->arg[1]))))
      return (VR)fail(V->R, "v:arguments");
    want = (int)strlen(t);
    if (!vallopen(V, c, want)) return 0;
  }
  if (want > 8) return (VR)fail(V->R, "v:arguments");
  /* a test of the first result comes next, maybe after moves to variables */
  for (; GET_OPCODE(next = VF->code[test]) == OP_MOVE; test++)
    if (VF->off + GETARG_B(next) == to) at = VF->off + GETARG_A(next);
  fork = opt && GET_OPCODE(next) == OP_TEST && VF->off + GETARG_A(next) == at &&
         want > 0 && VF->scan->lend[c->pc + 1 - VF->scan->head] == 0;
  saw = vtier1saw(VF->scan->p, c->pc);  /* (of the first result) */
  if (opt && !fork && (saw & 1 << TY_NIL)) any = 1;
  a[0] = c->fn;
  memcpy(a + !own, c->arg, (size_t)n * sizeof(VR));
  k = own ? c->k : vcallrow(V, c);
  n += !own;
  k |= n << 8;
  if (V->nargs < JIT_CALLROOM) V->nargs = JIT_CALLROOM;
  sn = vsnapnow(V);
  for (j = 0; j < (n - 1) / 3 * 3; j += 3)
    append(V, VO_ARG, 0, a[j], a[j + 1], a[j + 2], j, V->st.block);
  for (; n % 3; n++) a[n] = 0;
  r = append(V, VO_FAST, fork ? TY_BOOL : 0, a[j], a[j + 1], a[j + 2], k, V->st.block);
  VI(r)->exit = sn;
  if (fork) {
    int yes, no;
    VState st;
    vbranch(V, VC_EQ, r, vkbool(V, 1), &yes, &no);
    if (V->R->why) return 0;
    st = V->st;
    V->st.block = (VR)no;
    for (j = 0; j < want; j++) V->st.s[to + j] = vconstbits(V, TY_NIL, 0);
    vmoved(V, c->pc + 1, test);
    vgoto(V, test, 0);
    V->st = st; V->st.block = (VR)yes;
  }
  for (j = 0; j < want; j++) {
    int ty = *t == 's' ? TY_STR : TY_INT;
    if (nr > 0 && j >= nr && !luaJ_mutated("t2.val.fewer")) {  /* (it gives no more) */
      V->st.s[to + j] = vconstbits(V, TY_NIL, 0); continue;
    }
    if (*t == 'n') {
      const TValue *o = frameval(V->R, to);
      ty = vexpect(vfact(V, VF->code + c->pc), o && ttisfloat(o) ? TY_FLT : TY_INT);
    }
    if (j == 0 && (saw & ~(1 << TY_NIL)) == 1 << TY_INT) ty = TY_INT;  /* (match with '()') */
    if (any) {
      if ((k = vnewspare(V, 1)) == 0) return 0;
      VI(append(V, VO_COPY, 0, 0, 0, 0, VSPARE | k, V->st.block))->d = (VR)(VSPARE | j);
      V->itemty[V->st.s[to + j] = append(V, VO_ANY, TY_WAYS, 0, 0, 0, k, V->st.block)] =
        (unsigned char)ty;
    }
    else V->st.s[to + j] = vtmp(V, r, j + 1, ty, sn);
    if (t[1]) t++;
  }
  if (fork) { vmoved(V, c->pc + 1, test); vgoto(V, test, 0); V->dead = 1; }
  return 0;
}

/* }====================================================== */


/*
** {======================================================
** Tables
** =======================================================
*/

/* getmetatable of a value of any type: that or nil */
static VR vanymeta (VC *V, VR x, const TRFact *f) {
  VR m;
  if (!V->loop) PUREG(VO_NODUE, 0, 0, 0, 0, vhere(V, V->st.block));  /* (see 'vlibcall') */
  if (f && (f->failed & FAILED_PLACE))  /* (one has a '__metatable') */
    return (VR)fail(V->R, "v:metatable");
  x = vways(V, x);
  m = WORLD(VO_MTOF, TY_TAB, x, 0, luaJ_mutated("t2.val.mtofmt") ? 0 :
            (int)offsetof(Table, metatable));  /* (what it reads: see 'vapart') */
  return append(V, VO_OPT, TY_OPT, m,
                vintarith(V, VO_SHR, PURE(VO_NEG, TY_INT, m, 0, 0), vconstint(V, 63)), 0, 0,
                V->st.block);
}

/* getmetatable(t): that of a class without '__metatable', by its layout, or after that failed
   (it was of another class) as for a value of any type */
static VR vgetmeta (VC *V, const VLibCall *c) {
  const TRFact *f = vfact(V, VF->code + V->pc);
  VR t = c->arg[0], guard, m;
  if (VISOBJ(t)) t = vreal(V, t);
  if (V->R->why) return 0;
  if (VI(t)->ty != TY_TAB || V->example[t] == NULL || f) return vanymeta(V, t, f);
  m = vmeta(V, t, &guard);
  if (V->R->why || m == 0) return vconstbits(V, TY_NIL, 0);
  if (!vlacks(V, m, luaJ_name(V->R->L, NM_META), guard)) {
    VR h = WORLDG(VO_LIB, TY_INT, m, m, VL_HIDDEN, guard);
    if (!luaJ_mutated("t2.val.hidden")) PURE(VO_IS, TY_INT, h, vconstint(V, 0), 0);
  }
  return m;
}

/* setmetatable(t, m), where 't' was made here and has none yet */
static VR vsetmetatable (VC *V, const VLibCall *c) {
  VR t = c->arg[0], m = c->arg[1];
  uint32_t nc;
  if (t == m && !luaJ_mutated("t2.val.ownmeta")) return (VR)fail(V->R, "v:metatable");
  if (VI(m)->ty == TY_NIL && VISOBJ(t) && vobmeta(V, t) == 0) return t;
  if (VISOBJ(m)) {
    t = vrealin(V, m, t);
    m = vreal(V, m);
  }
  if (V->R->why) return 0;
  if (VI(m)->ty == TY_TAB && V->example[m] != NULL &&
      nodeof(vtable(V, m), VEVENT(V, TM_GC), &nc) == NULL) {
    vhasnt(V, m, TM_GC, 0);
    if (VISOBJ(t) && vobmeta(V, t) == 0) {
      if (vobset(V, t, VMT, 0, m)) return t;
      t = vreal(V, t);
    }
    if (V->R->why) return 0;
    if (VISCOPY(t) ? vtable(V, t)->metatable == NULL :
                     VI(t)->op == VO_NEW && VI(t)->c == 0) {
      if (!ISFRESH(t) || VI(t)->d != V->st.v[VK_WORLD])
        PURE(VO_IS, 0, WORLD(VO_PTR, TY_TAB, t, 0, (int)offsetof(Table, metatable)),
             vconstint(V, 0), 0);  /* (it has none, whatever the one in its slot has) */
      vbarrier(V, t, m, VB_TABLE);
      vsetmeta(V, t, m, 0);
      return t;
    }
  }
  return (VR)fail(V->R, "v:metatable");
}

/* rawget(t, key): an item; or a name, where the layout of 't' tells whether the field is there.
   (An operator's metamethod that calls it could not be compiled in place otherwise.)  Or once
   that failed, and with other keys: wherever it is, a value of any type */
static VR vfieldof (VC *V, const VLibCall *c) {
  VR t = c->arg[0], key = c->arg[1], guard = 0;
  Table *h = vtable(V, t);
  const TString *s = (const TString *)V->example[key];
  int first = (vfact(V, VF->code + V->pc) == NULL);
  TValue item;
  if (first && VI(key)->ty == TY_INT && vseen(V, t, 1, &item)) {  /* a list */
    V->raw = 1; key = vitem(V, t, key, 0); V->raw = 0;
    return key;
  }
  if (first && h && ISK(key) && VI(key)->ty == TY_STR && strisshr(s) && vlayout(V, t, &guard)) {
    const TValue *o = vseenkey(V, h, s);
    if (V->R->why == NULL && isabstkey(o)) return vconstbits(V, TY_NIL, 0);
    if (V->R->why == NULL && !ttisnil(o))
      return luaJ_mutated("t2.val.rawnil") ? vnamed(V, t, s, 0, 0) : vrawnamed(V, t, s);
  }
  V->R->why = NULL;
  return vrawany(V, t, key);
}

/* {table.unpack(t)}: a copy of the list, made at once; the SETLIST that follows has nothing
   left to do ('voblist').  It looks like 't' */
static VR vcopylist (VC *V, const VLibCall *c) {
  Instruction i = VF->code[c->pc + 1];
  VR t = c->arg[0], o, x, r;
  const JitTpl *d;
  Table *e;
  int s;
  if (c->want >= 0 || GET_OPCODE(i) != OP_SETLIST || GETARG_vC(i) != 0 || TESTARG_k(i) || VFACT ||
      (V->frame == 0 && V->tier1[c->pc + 1 - VF->scan->head]) ||
      (o = V->st.s[c->to - 1], !VISOBJ(o)) || OB(o)->n > 0 ||
      (d = OB(o)->tpl, d->t.asize > 0 || !isdummy(&d->t))) return (VR)fail(V->R, "v:list");
  if ((e = (Table *)tmem(V->R, sizeof(*e))) == NULL) return 0;
  *e = d->t;
  if (V->example[t]) {
    e->array = vtable(V, t)->array;
    e->asize = vtable(V, t)->asize;
  }
  if (V->nargs < 2) V->nargs = 2;
  x = vsnapnow(V);
  r = append(V, VO_FAST, TY_TAB, t, vconstint(V, (lua_Integer)ADDR(d)), 0, c->k | 2 << 8,
             V->st.block);
  VI(r)->exit = x;
  V->example[r] = e;
  for (s = 0; s < V->nobnames; s++)
    if (V->st.s[s] == o) V->st.s[s] = r;
  return 0;
}

/* table.unpack(t, i, j) of a list that has as many items as are wanted, or as this one */
static VR vunpack (VC *V, const VLibCall *c) {
  VR t = c->arg[0], i = c->n > 1 ? c->arg[1] : vconstint(V, 1), r[8], u, v;
  Table *h = vtable(V, t);
  int want = c->want, j;
  lua_Integer x, y, n;
  if (want < 0 && c->n == 1 && GET_OPCODE(VF->code[c->pc + 1]) == OP_SETLIST)
    return vcopylist(V, c);
  vnometa(V, t, TM_LEN);
  v = vemit(V, VO_LEN, TY_INT, t, 0, 0, 0, VK_TAGS, 0);  /* (always: the next one begins there) */
  u = vbase(V, i, &x);
  if (c->n == 3) {
    v = vbase(V, c->arg[2], &y);
    n = intop(-, y, x);
    if (u != v || (n = n + 1) < 0 || n > 8 || (!u && (x <= y) != (n > 0)))
      return (VR)fail(V->R, "v:list");
    if (u) PURE(VO_GE, 0, n ? c->arg[2] : i, n ? i : c->arg[2], 0);  /* (no overflow) */
  }
  else {
    if (u || x < 1 || x > 8 || h == NULL || VFACT) return (VR)fail(V->R, "v:list");
    n = want;
    if (n < 0) {  /* (that must not move where the program's next '#' begins) */
      unsigned hint = h->asize > 0 ? *lenhint(h) : 0;
      n = l_castU2S(luaH_getn(V->R->L, h)) - x + 1;
      if (h->asize > 0) *lenhint(h) = hint;
    }
    if (n < 0 || n > 8) return (VR)fail(V->R, "v:list");
    y = n + x - 1;
    if (luaJ_mutated("t2.val.unpack")) ;
    else if (want < 0) PURE(VO_IS, TY_INT, v, vconstint(V, y), 0);
    else {
      PURE(VO_GE, 0, v, vconstint(V, y), 0);
      if (!luaJ_mutated("t2.val.unpackmax")) PURE(VO_GE, 0, vconstint(V, 200), v, 0);
    }                                                    /* (more may be an error) */
  }
  if (want >= 0 && (c->n < 3 || want < n) && !luaJ_mutated("t2.val.unwanted"))
    vnometa(V, t, TM_INDEX);  /* (it is called for the others, too) */
  for (j = 0; j < n; j++)
    r[j] = want < 0 || j < want ? vitem(V, t, vaddk(V, i, j), 0) : 0;
  return vresult(V, c, r, (int)n);
}

static VR vsizeof (VC *V, const VLibCall *c) {
  return vemit(V, VO_LEN, TY_INT, c->arg[0], 0, 0, 0, VK_TAGS, 0);
}

/* rawset(t, k, v) */
static VR vrawset (VC *V, const VLibCall *c) {
  VR t = c->arg[0], k = c->arg[1];
  if (VI(k)->ty == TY_INT && vfact(V, VF->code + V->pc) == NULL) {
    V->raw = 1; (void)vitem(V, t, k, c->arg[2]); V->raw = 0;
  }
  else vsetany(V, t, 0, vways(V, k), VRAW, c->arg[2]);
  return t;
}

/* next(t, k), of any types */
static VR vnextof (VC *V, const VLibCall *c) {
  TValue o[2];
  VR r[2];
  int k, ty[2];
  if (c->want < 0) return (VR)fail(V->R, "v:arguments");  /* (one or two) */
  if (!ventries(V, c->arg[0], ty, o) ||
      vnextkey(V, c->arg[0], vways(V, c->arg[1]), &k) == 0) return 0;
  r[0] = vspare(V, k, &o[0]); r[1] = vspare(V, k + 1, &o[1]);
  return vresult(V, c, r, 2);
}

/* the iterator of 'ipairs', called by the program itself: the next index and its item, or
   one nil at the end, which is a way of its own */
static VR vlistnext (VC *V, const VLibCall *c) {
  VR r[2], x;
  int ty, yes, no;
  r[0] = vaddk(V, c->arg[1], 1);
  r[1] = x = vitem(V, c->arg[0], r[0], 0);
  if (V->R->why) return 0;
  ty = VI(x)->ty;
  if (ty == TY_NIL) return vresult(V, c, &x, 1);
  if (ty == TY_OPT || ty == TY_WAYS) {
    vbranchnil(V, x, &yes, &no);
    if (V->R->why) return 0;
    V->st.block = (VR)no;
    r[1] = vconstbits(V, TY_NIL, 0);
    vresult(V, c, &r[1], 1);
    if (V->R->why || vpend(V, V->frame, c->pc + 1, 1) == NULL) return 0;
    V->st.block = (VR)yes;
    r[1] = ty == TY_OPT ? vsettle(V, x, 1) : x;
  }
  return vresult(V, c, r, 2);
}

/* table.insert(t, v) */
static VR vinsert (VC *V, const VLibCall *c) {
  VR t = c->arg[0];
  if (c->want != 0) return (VR)fail(V->R, "v:arguments");
  vnometa(V, t, TM_LEN); vnometa(V, t, TM_NEWINDEX);
  vitem(V, t, vaddk(V, vemit(V, VO_LEN, TY_INT, t, 0, 0, 0, VK_TAGS, 0), 1), c->arg[1]);
  return 0;
}

/* table.remove(t) */
static VR vremove (VC *V, const VLibCall *c) {
  VR t = c->arg[0];
  vnometa(V, t, TM_LEN);
  return vtake(V, t, vemit(V, VO_LEN, TY_INT, t, 0, 0, 0, VK_TAGS, 0));
}

/* what changes a list, by its function of ljit_r_lib.c: table.insert and table.remove with a
   position (this gives one value), and table.move (this gives a table that it got) */
static VR vchange (VC *V, const VLibCall *c) {
  char how = vlib[c->k].name[0];
  VR a[6] = {0}, sn;
  int j, n = c->n, k = 0;
  if ((how == 'i' && c->want != 0) || c->want < 0) return (VR)fail(V->R, "v:arguments");
  for (j = 0; j < n; j++) a[j] = VPAIR(c->arg[j]) ? vways(V, c->arg[j]) : c->arg[j];
  if (how == 'r' && c->want > 0 && (k = vnewspare(V, 1)) == 0) return 0;
  if (V->nargs < n + 2) V->nargs = n + 2;
  sn = vsnapnow(V);
  j = (n - 1) / 3 * 3;
  if (j > 0) append(V, VO_ARG, 0, a[0], a[1], a[2], 0, V->st.block);
  vwrite(V, VO_CHANGE, 0, a[j], a[j + 1], a[j + 2], 0, c->k | n << 8, VK_ARR);
  VI(V->st.v[VK_ARR])->exit = sn;
  vitemsset(V, 0);
  if (k) {
    TValue o;
    VI(append(V, VO_COPY, 0, 0, 0, 0, VSPARE | k, V->st.block))->d = (VR)(VSPARE | n);
    if (!vseen(V, a[0], 1, &o)) setnilvalue(&o);
    return vspare(V, k, &o);
  }
  return how == 'm' && n == 5 ? a[4] : a[0];
}

/* }====================================================== */


/*
** {======================================================
** The call
** =======================================================
*/

/* assert: all of its arguments, of which the first one must be true */
static VR vassert (VC *V, const VLibCall *c) {
  VR x = c->arg[0];
  if (VI(x)->ty == TY_NIL) return (VR)fail(V->R, "v:assert");
  if (VI(x)->ty == TY_BOOL) PURE(VO_IS, 0, x, vkbool(V, 1), 0);
  return vresult(V, c, c->arg, c->n);
}

/* the C function 'r' as the constant that it is now (a check) */
static VR vconstfn (VC *V, VR r) {
  VR k;
  if (ISK(r) || VI(r)->ty != TY_CFN) return r;
  k = vconstbits(V, TY_CFN, ADDR(V->example[r]));
  PURE(VO_IS, TY_CFN, r, k, 0);
  return k;
}

/* a C function could be called here, whose arguments end before register 'end' of the
   frame: a real call would find a CallInfo and stack slots */
static void vccall (VC *V, int end) {
  if (VF->off + end > V->calltop) V->calltop = VF->off + end;
  PURE(VO_ROOM, 0, 0, 0, VF->depth);
  PURE(VO_CCALLS, 0, 0, 0, 0);
}

/* arguments of types that no row has: numbers of either type are floats, or for a function
   of strings integers.  One of 'math' takes the float for the integer, too: returns the tag */
static VR vconvert (VC *V, char lib, VLibCall *c) {
  int j;
  if (lib == 'm' && c->n == 1 && VI(c->arg[0])->ty == TY_MIX) {
    VR tag = VI(c->arg[0])->b;
    c->arg[0] = vtoexact(V, c->arg[0]);
    return tag;
  }
  for (j = 0; j < c->n; j++)
    c->arg[j] = lib == 's' && ISNUM(c->arg[j]) ? vtoint(V, c->arg[j]) : vonlyflt(V, c->arg[j]);
  return 0;
}

/* the call of a C function at 'pc' with 'n' arguments */
static int vlibcall (VC *V, int pc, int n) {
  Instruction i = VF->code[pc];
  TR *R = V->R;
  int a = GETARG_A(i), j, k;
  char lib = 'r';
  const char *name = "";
  VR r, tag = 0;
  VLibCall c;
  c.pc = pc; c.n = n; c.fn = RD(a); c.to = VF->off + a;
  c.want = (GET_OPCODE(i) == OP_TAILCALL ? 0 : GETARG_C(i)) - 1;
  if (VI(c.fn)->ty == TY_CFN) {
    c.fn = vconstfn(V, c.fn);
    name = luaJ_libname((lua_CFunction)(uintptr_t)KINT(c.fn), &lib);
  }
  else if (V->example[c.fn] == NULL || ((CClosure *)V->example[c.fn])->f != luaJ_libfn('r', ""))
    return fail(R, "v:function");
  if (GET_OPCODE(i) == OP_TFORCALL || n < 0 || n > 8) return fail(R, "v:arguments");
  if ((k = vrow(V, lib, name, NULL, -1)) == 0) return fail(R, "v:library function");
  if (vunseen(V, pc)) return fail(R, "v:call not seen");
  for (j = 0; j < n; j++) {
    char t = vletter(k, j);
    if (t == '*' || t == 'w') c.arg[j] = RDANY(a + 1 + j);
    if (t != '*' && (t != 'w' || VI(c.arg[j])->ty != TY_WAYS)) c.arg[j] = RD(a + 1 + j);
    VDECIDED(c.arg[j]);
    if (VISOBJ(c.arg[j]) && t != 'w' && t != 'o') c.arg[j] = vreal(V, c.arg[j]);
  }
  if (R->why) return 0;
  if ((c.k = vrow(V, lib, name, c.arg, n)) == 0) {
    tag = vconvert(V, lib, &c);
    if ((c.k = vrow(V, lib, name, c.arg, n)) == 0) return fail(R, "v:library function");
  }
  vccall(V, a + 1 + n);
  if (!V->loop && vlib[c.k].res == TY_STR) {  /* its string may be one that is there, but a
                                                collection runs (a loop makes more) */
    PUREG(VO_NODUE, 0, 0, 0, 0, vhere(V, V->st.block));
  }
  r = (vlib[c.k].make ? vlib[c.k].make : voperation)(V, &c);
  if (r == 0 || R->why) return R->why == NULL;
  if (tag && VI(r)->ty == TY_FLT) {  /* (math.abs, also of the least integer) */
    PURE(VO_FIT, TY_FLT, r, tag, 0);
    r = PURE(VO_NUM, TY_MIX, r, tag, 0);
  }
  if (c.want < 0) { V->st.s[c.to] = r; V->st.open = (VR)(c.to + 1); }
  for (j = 0; j < c.want && (j == 0 || !luaJ_mutated("t2.val.oneresult")); j++)
    V->st.s[c.to + j] = j == 0 ? r : vconstbits(V, TY_NIL, 0);
  return R->why == NULL;
}

/* }====================================================== */


/*
** {======================================================
** Code
** =======================================================
*/

/* a random number to register 'd' */
static int vrandcode (VC *V, const VIns *i, int d) {
  TR *R = V->R;
  int a = vintreg(V, i->a, i->b ? 7 : ISCR), b;
  if (i->b) vlintscratch(V, i->a, 7);
  if (a < 0) return 0;
  if (i->ty == TY_FLT)
    return newitem(R, stencilnamed("tm_vrndf_%d", a)) >= 0 && movereg(R, TY_FLT, d, 7);
  if (ISK(i->b)) b = kitem(R, stencilnamed("t2_imov_%d_k", ISCR), pooli(R, KINT(i->b)));
  else b = (b = vintreg(V, i->b, ISCR)) >= 0 && movereg(R, TY_INT, ISCR, b);
  return b && newitem(R, stencilnamed("tm_vrndi_5_%d", a)) >= 0 && movereg(R, TY_INT, d, ISCR);
}

/* the floats that are needed after 'r', a call, or at its exit are in registers
   below this one */
int vfloats (const VC *V, VR r) {
  int k = 0, j;
  const VSnap *s = &V->snaps[VHASX(VI(r)->op) ? VI(r)->exit : 0];
  VR u;
  if (!V->usesflt) return 0;
  for (u = 1; u < V->nir; u++)
    if (V->loc[u] >= k && VISFLT(u) && V->pos[u] < V->pos[r] &&
        V->end[u] > V->pos[r]) k = V->loc[u] + 1;
  for (j = VI(r)->exit == 0 || luaJ_mutated("t2.val.exitf") ? 0 : s->n; j-- > 0; ) {
    u = V->snapslots[s->at + j].v;
    if (VISFLT(u) && !ISK(u) && V->loc[u] >= k) k = V->loc[u] + 1;
  }
  return k;
}

/* arguments 'at' and on of the next VO_FAST */
static int vargcode (VC *V, const VIns *i, int at) {
  at += V->top + V->nspill;
  return vtoslot(V, i->a, at) && (!i->b || vtoslot(V, i->b, at + 1)) &&
         (!i->c || vtoslot(V, i->c, at + 2));
}

/* a function of values in slots; its result, a string, to register 'd'; or are there
   results (a boolean); or they stay where they are */
static int vfastcode (VC *V, VR r, int d) {
  TR *R = V->R;
  const VIns *i = VI(r);
  int k = i->k & 0xff, n = i->k >> 8, to = V->top + V->nspill, it, a;
  if (vlib[k].make == vsub) {  /* (it has a stencil) */
    if (!vinreg(V, i->c, ISCR) || newitem(R, JIT_ST_tm_vfbits_5) < 0) return 0;
    if (V->loc[i->a] < 0 && V->loc[i->a] > VSPILL) to = -1 - V->loc[i->a];
    else if ((a = vintreg(V, i->a, ISCR)) < 0 || !storeslot(R, TY_INT, a, to)) return 0;
    if (!vinreg(V, i->b, ISCR)) return 0;
    it = slotitem(R, stencilnamed("tm_vsub_5_%d", vfloats(V, r)), to);
    return exititem(R, it, vexitref(V, i->exit, EX_INTERP)) && movereg(R, TY_INT, d, ISCR);
  }
  if (!vargcode(V, i, (n - 1) / 3 * 3) ||
      (it = slotitem(R, stencilnamed("tm_vfast_%d", vfloats(V, r)), to)) < 0) return 0;
  R->items[it].a = (uint32_t)n;
  R->items[it].pc0 = ADDR(vlibfast(k));
  R->items[it].x0 = vexitref(V, i->exit, EX_INTERP);
  R->items[it].x1 = vcheckref(V, i);
  if (i->ty == 0) return 1;
  if (i->ty == TY_BOOL)
    return slotitem(R, JIT_ST_tm_vsome_5, to) >= 0 && movereg(R, TY_INT, d, ISCR);
  return slotitem(R, stencilnamed("t2_lmi_%d", d), to + n) >= 0;
}

/* the float 'v' in F7 */
static int vinf7 (VC *V, VR v) {
  int s = vfltreg(V, v, 7);
  return s >= 0 && movereg(V->R, TY_FLT, 7, s);
}

/* C_BINARY and C_REM */
static int vbinary (VC *V, const VIns *i, int d) {
  TR *R = V->R;
  const VLib *f = &vlib[i->k];
  int a, b, ok;
  if (!VISFLT(i->a)) {
    if ((b = vintreg(V, i->b, d == ISCR ? 7 : ISCR)) < 0) return 0;
    if (b == d && f->code == C_REM) {
      if (!movereg(R, TY_INT, ISCR, b)) return 0;
      b = ISCR;
    }
    if (b == d) { b = vintreg(V, i->a, ISCR); a = d; }
    else a = vintreg(V, i->a, d);
    return a >= 0 && b >= 0 && movereg(R, TY_INT, d, a) &&
           newitem(R, stencilnamed("%s_%d_%d", f->st, d, b)) >= 0;
  }
  if (!vinf7(V, i->a)) return 0;
  if (ISK(i->b)) ok = kitem(R, stencilnamed("%s_7_k", f->st), poolf(R, knum(V, i->b)));
  else if (VHASREG(i->b)) ok = newitem(R, stencilnamed("%s_7_%d", f->st, V->loc[i->b])) >= 0;
  else ok = slotitem(R, stencilnamed("%s_7_m", f->st), -1 - V->loc[i->b]) >= 0;
  return ok && movereg(R, i->ty, d, f->res == TY_FLT ? 7 : ISCR);
}

/* the operation of row k in register 'd' */
static int vlibcode (VC *V, VR r, int d) {
  TR *R = V->R;
  const VIns *i = VI(r);
  const VLib *f = &vlib[i->k];
  int a;
  Item *t;
  switch (f->code) {
    case C_READ: return vtemplate(V, i, d, f->st, 0) != NULL;
    case C_CHAR:
      if (!(t = vtemplate(V, i, d, f->st, 0))) return 0;
      t->x0 = vexitref(V, i->exit, EX_INTERP);
      return 1;
    case C_UNARY:
      return (a = VISFLT(i->a) ? vfltreg(V, i->a, d) : vintreg(V, i->a, d)) >= 0 &&
             movereg(R, VI(i->a)->ty, d, a) && newitem(R, stencilnamed("%s_%d", f->st, d)) >= 0;
    case C_BINARY: case C_REM: return vbinary(V, i, d);
    case C_ROUND:
      return vinf7(V, i->a) &&
             exititem(R, newitem(R, stencilnamed("%s_%d_7", f->st, d)), vcheckref(V, i));
    case C_STRINGS:
      if (!vinreg(V, i->b, ISCR) || newitem(R, JIT_ST_tm_vfbits_5) < 0 ||
          !vinreg(V, i->a, ISCR) || !(t = item(R, stencilnamed("%s_%d", f->st, vfloats(V, r)))))
        return 0;
      t->pc0 = ADDR(f->f);
      return movereg(R, TY_INT, d, ISCR);
    default:  /* C_MOD, by a stencil of its own for a power of 2; C_CALL */
      if (f->code == C_MOD && ISK(i->b) && knum(V, i->b) >= 1 && ispow2f(knum(V, i->b))) {
        lua_Number m = knum(V, i->b);
        if ((a = vfltreg(V, i->a, 7)) < 0 ||
            !(t = item(R, stencilnamed("t2_fmodp_%d_%d", d, a)))) return 0;
        memcpy(&t->pc0, &m, sizeof(m));
        t->kc = poolf(R, 1 / m);
        return 1;
      }
      if (i->b == 0) ;
      else if (ISK(i->b)) {
        if (!kitem(R, stencilnamed("t2_imov_%d_k", ISCR), poolf(R, knum(V, i->b)))) return 0;
      }
      else if (VHASREG(i->b)) {
        if (newitem(R, stencilnamed("t2_vbits_5_%d", V->loc[i->b])) < 0) return 0;
      }
      else if (vget(V, i->b, 7) < 0 || newitem(R, stencilnamed("t2_vbits_5_7")) < 0) return 0;
      if (!vinf7(V, i->a) || !(t = item(R, stencilnamed("%s_%d", f->st, vfloats(V, r))))) return 0;
      t->pc0 = ADDR(f->f);
      return movereg(R, TY_FLT, d, 7);
  }
}

/* }====================================================== */
