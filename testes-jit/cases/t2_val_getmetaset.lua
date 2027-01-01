-- The table that __index of a class gives gets a class or a field of its own during a loop.
local srcs={[[local o,mt,m2,n,at=... local ix='__index' local s=0
for j=1,3 do local P={b=j} mt[ix]=P
 for i=1,n do s=(s*31+(o.color or 0))%1000003 if i==at then setmetatable(P,m2) end end end return s]],
[[local o,mt,m2,n,at=... local ix='__index' local s=0
for j=1,3 do local P={b=j} mt[ix]=P
 for i=1,n do s=(s*31+(o.color or 0))%1000003 if i==at then P.color=i end end end return s]],
[[local o,mt,m2,n,at=... local ix='__index' local s=0
for j=1,3 do local P={b=j} mt[ix]=P setmetatable(P,m2)
 for i=1,n do s=(s*31+(o.color or 0))%1000003 if i==at then P.color=i end if i==at+2 then P.color=nil end end end return s]]}
local function mko(r) local t={} for j=1,r%7 do t["a"..(j*r)%11]=j end return t end
for v,sr in ipairs(srcs) do local f=load(sr) for r=1,80 do local mt={__index=0}
 local o=setmetatable(mko(r),mt)
 local ok,s=pcall(f,o,mt,{__index={color=r}},30,r<50 and r%30+1 or 1000) print(v,r,ok,s) end end
