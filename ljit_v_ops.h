/*
** $Id: ljit_v_ops.h $
** The region compiler (ljit_v.h): the operations of the table of values
** See Copyright Notice in lua.h
**
** OP(name, what it is, its operands, its memory, its template, the holes of that): the operands
** are 'a' to 'd' of VIns; k is its constant.  What:
** V_VAL    a value
** V_CHK    a check: if it is not so, the region is left by its 'exit', and may learn
** V_PUT    it changes memory, and has no value
** V_EXIT   it is no check, but has an exit too
** V_DO     anything else
** V_PART   (and) it reads nothing but the place that 'a', 'b' and k name, or what no metatable
**          tells: a store to another place, or of a metatable, does not count ('vapart')
** V_LONG   (and) it may take long: it calls C code for tables or strings of any size (VO_LIB: if
**          it compares two strings).  Hooks are looked for in each turn of a loop with one ('slow')
** Its memory: what makes it safe, and what is known behind it ('vprove' in ljit_v_test.c)
** 0        it reads none, or only what is always there, and nothing is known behind it
** M_OBJ    it looks into the object a, which knows its bounds
** M_PTR    the same at a + k: an upvalue of a function must be there
** M_AT     it reads or writes at a + b + k, which must be there
** M_READ   the same, and there must be a value of type 'ty'
** M_SOME   a must have been checked to be a table, or the b of the VO_OPT k to be 1
** M_THERE  M_OBJ, and the items or keys that it names are there
** M_ITEMS  the same, and the items have its type
** M_TAG    M_AT, and there is a value of type 'ty' (VO_PUTNUM: a number)
** M_TYPE   the value that a VO_FIND led to has type k
** and what it changes in memory, if anything ('vwrite'):
** W_PLACE  what is at a + b + k, or the metatable of a: its kinds of memory ('vwriteat')
** W_ARRAY  where the array of table a is
** W_ITEMS  any items of any table; VO_SET with a key: any fields, too
** W_OTHER  only what no value here is loaded from
** The template of a usual operation; 'vvaluecode' and 'veffectcode' (ljit_v_code.c) have the
** code of the others.  In its name (see 'vtemplate'):
** %r       the register of the result
** %a..%d   that of the operand; one that is in memory, or a constant, comes into the first
**          free one of the scratch registers 5, 7 and 6, or into the one that follows
** %B..%D   the same, or 'k' if there is none
** %t       'f' for a float, else 'i'
** %e       'e' if its tag has two variants, see VEITHER
** The holes, and what goes to or comes from fixed registers:
** H_K      A is k                      H_SLOT   RA is slot k, or that of a VO_GET's result
** H_TAG    B is the tag of type 'ty'   H_KTAG   B is the tag of type k
** H_MEMA   RA is the slot where a is   H_MEMB   RB is the slot where b is
** H_WHY    X0 is its exit, which learns why
** H_T1     X0 is its exit, where tier 1 goes on
** H_A5     a comes in register 5       H_B5, H_C5: so does b, or c
** H_IN5    something else is in register 5
** H_OUT    the result is left in the scratch register, 5 or, of a float, 7
** The order counts: arithmetic from ADD to SHR, as in Lua's opcodes; from PUT on: always done
*/

OP(NOP,     V_DO,           U_AB, 0)
OP(K,       V_VAL,          U_AB, 0)
OP(OBJ,     V_VAL,          U_AB, 0)
OP(SLOT,    V_VAL,          U_AB, 0)
OP(SLOTN,   V_VAL,          U_AB, 0,       "tm_vslotn", H_SLOT | H_WHY | H_OUT)
            /* the number in slot k as a float (a check, too: that it is the same) */
OP(SLOTV,   V_VAL,          U_AB, 0,       "t2_lm%t_%r", H_SLOT)
            /* what is in slot k: a 'ty', or it does not matter */
OP(SLOTIS,  V_VAL,          U_AB, 0)   /* 1, or 0 if slot k is nil (a check, too: that it has a
                                       c otherwise) */
OP(SLOTA,   V_VAL,          U_AB, 0)   /* what was in slot k, of any type, now in spare slot
                                       d */
OP(SLOTI,   V_VAL,          U_AB, 0,       "tm_vsloti_5", H_SLOT | H_OUT)   /* the tag of slot k */
OP(PHI,     V_VAL,          U_AB, 0)   /* a or b, by the way that led here. An index of a loop
                                       that counts down: c is its last value, d the
                                       count */
OP(ADD,     V_VAL,          U_AB, 0)
OP(SUB,     V_VAL,          U_AB, 0)
OP(MUL,     V_VAL,          U_AB, 0)
OP(DIV,     V_VAL,          U_AB, 0)
OP(MOD,     V_VAL,          U_AB, 0)
OP(IDIV,    V_VAL,          U_AB, 0)
OP(BAND,    V_VAL,          U_AB, 0)
OP(BOR,     V_VAL,          U_AB, 0)
OP(BXOR,    V_VAL,          U_AB, 0)
OP(SHL,     V_VAL,          U_AB, 0)
OP(SHR,     V_VAL,          U_AB, 0)
OP(NEG,     V_VAL,          U_AB, 0)
OP(I2F,     V_VAL,          U_AB, 0)
OP(LIB,     V_VAL | V_LONG, U_AB, 0)   /* row k of 'vlib' of a and b */
OP(SUBIS,   V_VAL,          U_ABC, 0)   /* is a:sub(b, c) the constant string k? */
OP(BYTE,    V_VAL,          U_AB, M_OBJ)   /* the byte at a + b + k, which stays the same */
OP(RAND,    V_VAL,          U_AB, M_OBJ | W_OTHER)
            /* the next random number of the state at a: a float, or 0 to b */
OP(NUM,     V_VAL,          U_AB, 0)   /* the number a, a float, which stands for an integer if
                                       b is the tag of one (no code: exits store it, the
                                       rest uses a) */
OP(OPT,     V_VAL,          U_AB, 0)   /* the integer, float or table a if b is 1, or nil if it
                                       is 0 (no code) */
OP(NONE,    V_VAL,          U_AB, 0)   /* nil, on the way where the VO_OPT a is that (no
                                       code) */
OP(SOME,    V_VAL,          U_AB, M_SOME)   /* the table a, on the way where the VO_OPT k has one */
OP(ANY,     V_VAL,          U_AB, 0)   /* what the ways to this block put into spare slot k:
                                       only moved, and stored by exits */
OP(ANYEQ,   V_VAL,          U_AB, 0)   /* is the VO_ANY or VO_SLOTA a the constant b? */
OP(RAWEQ,   V_VAL | V_LONG, U_AB, 0,       "tm_vraweq_5", H_MEMA | H_MEMB | H_OUT)
            /* are the values a and b, of any type, equal without '__eq'? */
OP(LAST,    V_VAL,          U_AB, 0)   /* a + b after the loop with index a, which has made its
                                       last step */
OP(NEXTRA,  V_VAL,          U_AB, 0,       "tm_vnextra_%r", 0)
            /* the number of extra arguments of the region's function */
OP(UPV,     V_VAL,          U_AB, 0)   /* the address of upvalue k */
OP(PTR,     V_VAL | V_PART, U_AB, M_PTR,   "tm_vgeti_%r_k_%a", H_K)
            /* the pointer at a + k, which stays the same */
OP(FUN,     V_VAL,          U_AB, 0)   /* the closure a, where checks say that it still is
                                       there */
OP(FIX,     V_VAL | V_CHK,  U_AB, 0)   /* a, but if the tag b is that of an integer it is
                                       nearer to 0 than 2^53 (a check, too), and 0.0 for
                                       -0.0 */
OP(LEN,     V_VAL | V_CHK,  U_AB, M_OBJ,   "tm_vlen_%r_%a", H_WHY)   /* of table a (a check, too) */
OP(LIBX,    V_VAL | V_CHK,  U_AB, 0)   /* as VO_LIB, but it may refuse (a check, too) */
OP(FIND,    V_VAL | V_CHK,  U_AB, M_OBJ)   /* the address of what table a has for the string or
                                       object b, or of a nil (without an exit; placed as
                                       a check, since one of its tag follows) */
OP(SAME,    V_VAL | V_CHK,  U_AB, 0,       "tm_vsame_5", H_MEMA | H_MEMB | H_WHY | H_OUT)
            /* are the values a and b, of any type, equal? (a check, too: no '__eq') */
OP(ATIS,    V_VAL | V_CHK,  U_AB, M_TYPE)   /* 1, or 0 if a, which is a VO_FIND in table b, leads to
                                       a nil and b does not inherit that key (a check, too:
                                       that it has type k otherwise) */
OP(FAST,    V_VAL | V_CHK | V_PART | V_LONG, U_ABC, 0)
            /* function k & 255 of 'vlib', of k >> 8 & 255 values, a, b and c the last ones (a
               check, too) */
OP(CHANGE,  V_VAL | V_EXIT | V_LONG, U_ABC, W_ITEMS)  /* the same for one that changes items */
OP(ARG,     V_PUT,          U_ABC, W_OTHER)  /* a, b and c are values k and on for the next
                                       VO_FAST */
OP(RUN,     V_VAL | V_CHK,  U_AB, M_ITEMS, "tm_vrun%e_5_%a7", H_B5 | H_KTAG | H_WHY | H_OUT)
            /* how many items from b + 1 on have type k, up to where 'ipairs' ends (a check,
               too: that it ends there) */
OP(RUNM,    V_VAL | V_CHK,  U_AB, M_ITEMS, "tm_vrunm%e_5_%a7", H_B5 | H_KTAG | H_WHY | H_OUT)
            /* the same for a table with an '__index', where no item comes from there */
OP(NEXTK,   V_VAL | V_CHK | V_LONG, U_AB, M_OBJ)
            /* the first entry of table a after the key b goes to the spare slots k and k + 1,
               values of any type; 0: none. Not found: its exit */
OP(NEXT,    V_VAL | V_CHK,  U_AB, M_OBJ)   /* the first entry of table a after b (0: none, or
                                       before all): an index of its array part or, of type
                                       TY_POS, a node (a check, too: that it has only this
                                       part) */
OP(NODE,    V_VAL | V_CHK | V_PART, U_AB, M_OBJ,   "tm_vnode_5_%a7", H_SLOT | H_WHY | H_OUT)
            /* the node of table a whose key is in slot k (a check, too) */
OP(ITEMN,   V_VAL | V_CHK | V_PART, U_AB, M_READ)
            /* item b + k of the array at a (k >= VFIELD: the field at a + k - VFIELD), a number,
               as a float (a check, too: that it is the same, if 'exact') */
OP(GETA,    V_VAL | V_CHK,  U_AB, M_OBJ)   /* item b + k of table a, in its array or not (a check,
                                       too: its type) */
OP(GET,     V_PUT | V_EXIT | V_LONG, U_ABC, M_OBJ | W_OTHER)
            /* spare slot d becomes item b + k of table a, of any type; or, if c is a key, what is
               there, or what its metatables lead to (unless k is VRAW) */
OP(SET,     V_PUT | V_EXIT | V_LONG, U_ABC, M_OBJ | W_ITEMS)
            /* item b + k of table a becomes slot VTMP */
OP(TMPI,    V_VAL,          U_AB, 0,       "tm_vsloti_5", H_SLOT | H_OUT)
            /* the tag of what is in slot k */
OP(MTOF,    V_VAL | V_CHK,  U_AB, 0,       "tm_vmtof_5", H_SLOT | H_WHY | H_OUT)
            /* the metatable of what is in slot k, or 0 (a check, too: that it has no
               '__metatable') */
OP(ITEMT,   V_VAL | V_PART, U_AB, M_AT)   /* the tag at a + b + k, or of that field; d: the
                                       VO_ITEMN there */
OP(LOAD,    V_VAL | V_PART, U_AC, M_READ,  "tm_vget%t_%r_%C7_%a", H_K)
            /* of memory at a + 8 * c + k, where c is -b */
OP(STORE,   V_PUT,          U_ACD, M_AT | W_PLACE,  "tm_vput%t_%c_%D7_%a", H_K)
            /* c := memory at a + 8 * d + k, where d is -b */
OP(STAG,    V_PUT,          U_ABC, M_TAG | W_PLACE)
            /* the tag of c, whose type is 'ty', := the byte at a + b + k */
OP(BARR,    V_PUT,          U_AB, M_OBJ | W_OTHER)   /* see 'vbarrier' */
OP(PUTNUM,  V_PUT,          U_ABCD, M_TAG | W_PLACE)
            /* item b + k, or that field, becomes the number (d, c) as in VO_NUM, or the TY_WAYS
               c (then b is 0) */
OP(NEW,     V_VAL | V_EXIT, U_AB, 0)   /* a table with the keys of object k; no store. Its
                                       metatable is c while the world is d; it is like
                                       the one that was seen while the tags are 'mem' */
OP(FNEW,    V_VAL,          U_AB, 0)   /* the closure that k says ('VFn'): it is never made in
                                       the region, only by exits */
OP(BOUND,   V_CHK | V_PART, U_AB, M_THERE, "tm_vbnd_%B7_%a", H_K | H_WHY)
            /* b + k is an index of the array of table a (from 0) */
OP(TAG,     V_CHK | V_PART, U_AB, M_TAG,   "tm_vtag%e_%B7_%a", H_K | H_TAG | H_WHY)
            /* the byte at a + b + k is the tag of type 'ty' */
OP(ATTAG,   V_CHK,          U_AB, M_TYPE)   /* a VO_FIND a leads to a value of type k */
OP(ALL,     V_CHK,          U_ABC, M_ITEMS)  /* items b + k and so on, c more, have type 'ty'; k:
                                       VALLK */
OP(LID,     V_CHK | V_PART, U_AB, M_THERE, "tm_lid_%a", H_K | H_WHY)   /* table a has layout k */
OP(KEY,     V_CHK,          U_AB, M_THERE) /* table a has the string b at the place k ('Jcs.nc') */
OP(NOPAIRS, V_CHK,          U_AB, M_OBJ,   "tm_vnopairs_%a7", H_WHY) /* table a has no '__pairs' */
OP(ROOM,    V_CHK,          U_AB, 0)   /* a C function may be called, 'k' frames deep, whose
                                       arguments end before 'calltop' */
OP(NZ,      V_CHK,          U_AB, 0,       "t2_idivchk_%a", H_WHY)   /* a is neither 0 nor -1 */
OP(GE,      V_CHK,          U_AB, 0)   /* a is not less than b */
OP(BELOW,   V_CHK,          U_AB, 0,       "tm_vbelow_%a_%b", H_K | H_WHY)
            /* a + k is less than b, both unsigned */
OP(FIT,     V_CHK,          U_AB, 0)   /* the integer a is the same as a float: -2^53 .. 2^53;
                                       the float a, if b is the tag of an integer, as VO_FIX
                                       says (no result is -0.0) */
OP(GROW,    V_CHK,          U_AB, M_THERE | W_ARRAY)
            /* item b + k of table a is there, and nil or as 'ty' says; or the array was full up
               to it and grows */
OP(TMP,     V_VAL | V_CHK,  U_AB, 0)   /* what a VO_GET left in its slot, a 'ty'; TY_MIX: as a
                                       float. k & 3: 1: it may be an integer; 2: a VO_TMPIS
                                       says that it is one. k >> 2: not that, but this
                                       result of a VO_FAST, from 1 on */
OP(TMPIS,   V_VAL | V_CHK,  U_AB, 0,       "tm_vslotis_5", H_SLOT | H_KTAG | H_WHY | H_OUT)
            /* 1, or 0 if a VO_GET left a nil (a check, too: that it left a k) */
OP(UPS,     V_CHK,          U_AB, 0)   /* the address a is that of slot k */
OP(NUPS,    V_CHK,          U_AB, 0)   /* the address a is that of no slot of the region's
                                       function */
OP(SELF,    V_CHK,          U_AB, 0,       "tm_vself_%a", H_WHY)
            /* the closure a is the one that runs in the region */
OP(FROOM,   V_CHK,          U_AB, 0)   /* there is room for the frames of functions, see
                                       'vroom' */
OP(LEADS,   V_CHK,          U_AB, 0)   /* the metatable a leads to the closure c by the key
                                       b */
OP(IS,      V_CHK,          U_AB, 0)   /* a is the constant b; k: it is not */
OP(ITEM,    V_CHK,          U_AB, M_THERE, "tm_vitem_%b_%a7", H_SLOT | H_WHY)
            /* item b of table a is what slot k had at the entry */
OP(CCALLS,  V_CHK,          U_AB, 0,       "tr_ccalls", H_WHY)   /* a C function may be called */
OP(NODUE,   V_CHK,          U_AB, 0)   /* no collection is due */
OP(LITTER,  V_CHK,          U_AB, 0)
            /* what the loop from block k on, which ends here, did not have to make (k < 0:
               the region) counts for the next collection, and none is due */
OP(CLOSED,  V_CHK | V_PART, U_AB, 0,       "tr_noclose", H_SLOT | H_WHY)
            /* no variable from slot k on is an upvalue or to be closed (only a VO_T1 makes
               some) */
OP(PUT,     V_DO,           U_AB, 0)   /* a in the slot k, before a VO_T1 or a loop with one */
OP(COPY,    V_DO,           U_AB, 0)   /* the slot k becomes what slot d has, of any type (VSPARE |
                                       d: result d of the last VO_FAST, from 0 on); or the
                                       value of node a or, if d is 1, its key */
OP(EXTRA,   V_DO,           U_AB, 0,       "tm_vextra_5", H_A5 | H_SLOT)
            /* the slot k becomes extra argument a (from 1 on) of the region's function, or
               nil */
OP(TAILED,  V_DO,           0, 0,       "tr_tailed", 0)
            /* the region's function has called itself in the place of a return */
OP(T1,      V_DO,           0, 0)      /* the instruction k (VT1PC, in the frame VT1FR) as in
                                       tier 1: all is in the slots. c: L->top before it, or
                                       0. ty: 1: the function is known, 2: it is the
                                       region's own */
OP(VERIFY,  V_DO,           U_ABCD, 0) /* (test builds) what instruction k found at a, b and c
                                       is still so: d */
OP(CMP,     V_DO,           U_AB, 0)   /* a and b by the condition k: where the block goes */
OP(LOOP,    V_DO,           U_AB, 0)   /* count a, index b, step k: the end of a turn */
