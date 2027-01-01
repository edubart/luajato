-- A metamethod comes into a large or a small metatable during a loop that went by its absence.
local srcs={[[local t,mt,n,at,ev,fn,z=... local s=0 for i=1,n do t.w=i t.w=nil if i==at then mt[ev]=fn end s=s+1 end return s]],
[[local t,mt,n,at,ev,fn,z=... local s=0 for i=1,n do if t.w==nil then s=s+1 end if i==at then mt[ev]=fn end end return s]],
[[local t,mt,n,at,ev,fn,z=... local s=0 for i=1,n do s=s+#t if i==at then mt[ev]=fn end end return s]],
[[local t,mt,n,at,ev,fn,z=... local s=0 for i=1,n do if t==z then s=s+1 end if i==at then mt[ev]=fn end end return s]],
[[local t,mt,n,at,ev,fn,z=... local s=0 for i=1,n do t[i]=i if i==at then mt[ev]=fn end end return s]]}
local evs={"__newindex","__index","__len","__eq","__newindex"}
for v,sr in ipairs(srcs) do for big=0,1 do local f=load(sr) for r=1,80 do
 local cnt,mt=0,{a=1} local ev=evs[v]
 if big>0 then for i=1,40 do mt["f"..i]=i end mt[ev]=false mt[ev]=nil end
 local t=setmetatable({v=1},mt) local z=setmetatable({v=1},mt)
 if v==5 then t=setmetatable({},mt) end
 local s=f(t,mt,40,r<4 and 1000 or r%30+1,r<50 and 'f1' or ev,function(t,k,x) cnt=cnt+1 return 50 end,z)
 print(v,big,r,s,cnt,rawget(t,"w"),rawlen(t)) end end end
-- the metatable is a variable: nothing but its flags is read again
local srcs={[[local mt,n,at,ev,fn=... local s=0 for i=1,n do local o=setmetatable({},mt) o[1]=i s=s+(rawget(o,1) or 7) if i==at then mt[ev]=fn end end return s]],
[[local mt,n,at,ev,fn=... local s=0 for i=1,n do local o=setmetatable({a=1},mt) o.b=i s=s+(rawget(o,'b') or 7) if i==at then mt[ev]=fn end end return s]],
[[local mt,n,at,ev,fn,g=... local s=0 for i=1,n do local o=setmetatable({a=1},mt) g[1]=o s=s+#o+(o.b or 0) if i==at then mt[ev]=fn end end return s]]}
for v,sr in ipairs(srcs) do for big=0,1 do for _,ev in ipairs{"__newindex","__index","__len","__gc"} do local f=load(sr) for r=1,80 do
 local cnt,mt=0,{a=1} if big>0 then for i=1,40 do mt["f"..i]=i end end
 if ev~="__gc" then mt[ev]=false mt[ev]=nil end
 local g={0} local ok,s=pcall(f,mt,40,r%30+1,r<50 and 'f1' or ev,function(t,k,x) cnt=cnt+1 return 50 end,g)
 print(v,big,ev,r,ok,ok and s,ev~="__gc" and cnt) end end end end
