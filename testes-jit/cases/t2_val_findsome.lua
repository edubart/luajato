-- A field that is there or not, read again where another table's fields changed: its value is used
-- only behind the check that it is there.
local srcs={[[local p,n,h,w,z=... local s=0
for i=1,n do local a=p.t if a then s=s+1 end if h==i then local b=p.t s=s+b.y end w.z=z w.z=i end return s]],
[[local p,n,h,w,z=... local s=0
for i=1,n do local a=p.t if a then s=s+1 end w.z=z w.z=i if h==i then local b=p.t s=s+b.y+b.y end end return s]],
[[local p,n,h,w,z=... local s=0
for i=1,n do w.z=i w.z=z if h==i then local b=p.t s=s+b.y w.z=i local c=p.t s=s+c.y else local a=p.t if a then s=s+1 end end end return s]]}
local function mk(i) local p={} for j=1,i%6 do p["k"..(i*j)%7]=j end
 if i%3>0 then p.t=i%5==0 and {q=1,y=2} or {y=i,z=1} end return p end
for v,sr in ipairs(srcs) do local f=load(sr)
 for r=1,160 do local i=r if r<40 and i%3==0 then i=i+1 end local p=mk(i)
  print(v,r,f(p,40,p.t and r%9+3,{z=1},{})) end
 for r=1,20 do print(v,f(mk(r),40,false,{z=1},{})) end
 for r=1,20 do print(v,(pcall(f,mk(r),40,4,{z=1},{}))) end end
