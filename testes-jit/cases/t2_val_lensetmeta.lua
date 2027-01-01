-- #t before and after setmetatable of the same table, known by another name.
local src=[[local hs,n,mts,O1,O2,O3=...
for i=1,n do local h,g=hs[i%2+1],hs[(i+1)%2+1]
 local o={i,2,3}; hs[1].o=o hs[2].o=o
 local p=h.o; local a=#p; setmetatable(o,mts[i%#mts+1]); local b=#p; local q=g.o; O1[i]=a O2[i]=b O3[i]=#q end
local r={} for i=1,n do r[i]=O1[i]..":"..O2[i]..":"..O3[i] end return table.concat(r," ")]]
local A,B={__len=function() return 77 end},{x=1}
for v=1,3 do local f=load(src) for r=1,12 do
 local P=function() local t={} for i=1,200 do t[i]=0 end return t end
 print(f({{o={1}},{o={2}}},200,v==1 and {B,A} or (v==2 or r<9) and {B} or {A},P(),P(),P())) end end
