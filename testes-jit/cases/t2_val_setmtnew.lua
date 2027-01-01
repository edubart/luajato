-- A new table gets its class late in a turn, or on one of two ways.
local srcs={[[local n,a,b,w=... local s=0 for i=1,n do local o={k0=i} local y=w[i] for j=1,3 do if j>=y then setmetatable(o,a) end s=s+j end s=s+(o.k or 0) end return s]],
[[local n,a,b,w=... local s=0 for i=1,n do local o={k0=i} local y=w[i] for j=1,3 do if j>=y then setmetatable(o,a) s=s+o.k end s=s+j end end return s]],
[[local n,a,b,w=... local s=0 for i=1,n do local o={k0=i} local y=w[i] if y>2 then setmetatable(o,a) end for j=1,y do s=s+j end setmetatable(o,a) s=s+o.k end return s]]}
for v,sr in ipairs(srcs) do for prot=0,1 do local f=load(sr) for r=1,80 do
 local a={__index={k=r},__metatable=prot==1 and "no" or nil} local w={} for i=1,30 do w[i]=v==3 and 2 or 3 end
 if r>30 then w[r%20+10]=v==3 and 3 or 2 end
 local ok,s=pcall(f,30,a,nil,w) print(v,prot,r,ok,ok and s) end end end
