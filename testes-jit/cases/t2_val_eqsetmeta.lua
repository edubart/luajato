-- == of two tables before and after one of them gets a class, or the class gets __eq.
local srcs={[[local a,q,mt,n,at,H=... local s=0 for j=1,3 do local o={a=1} H[1]=o local p,w=H[a],q[1]
 for i=1,n do if p==w then s=s*2+1 else s=s*2 end s=s%1000003 if i==at then setmetatable(o,mt) end if p==w then s=s+5 end end end return s]],
[[local a,q,mt,n,at,H=... local s=0 local p,w=H[a],q[1]
 for i=1,n do if p==w then s=s*2+1 else s=s*2 end s=s%1000003 if i==at then mt[H[5] ]=H[6] end if p==w then s=s+5 end end return s]]}
for v,sr in ipairs(srcs) do local f=load(sr) for r=1,160 do
 local mt={__eq=function() return true end} if v==2 then mt={} end
 local other=({1,"x",{},2.5,{b=1},true})[r%6+1]
 local H={0,1,"x",{},"__eq",function() return true end}
 if v==2 and r%2==0 then H[1]=setmetatable({},mt) end
 local ok,s=pcall(f,r<60 and r%4+1 or r%3==0 and 1 or r%4+1,{other},mt,20,r<30 and 100 or r%4==0 and 7 or 100,H) print(v,r,ok,ok and s) end end
