-- A field is set between two reads through an __index function or table that reads it.
local src=[[local o,P,mt,k,n,G,at,q=... local ix='__index' local s=0
for i=1,n do local c=o.color; if i==at then %s end s=(s*31+c)%%1000003 end return s]]
local chs={"P.color=i","P.color=7.5","P[k]=i","G.color=i","mt[ix]=G","mt.__index=G","rawset(mt,ix,G)","o.color=i","o[k]=i","o.zz=i","P.zz=i",
"q.w=i","setmetatable(o,q)","setmetatable(P,mt)","P.color=nil","mt.__index=nil","P.color=i"}
local function mko(r) local t={} for j=1,r%7 do t["a"..(j*r)%11]=j end return t end
for c,ch in ipairs(chs) do do local f=assert(load((string.format(src,"@"):gsub("@",function() return ch end))))
 for r=1,60 do local P,G={color=1,b=2},{z=1,color=77}; local mt={__index=P}
  local o=setmetatable(mko(r),mt) if c==9 or c==3 then o.b=1 end
  local ok,s=pcall(f,o,P,mt,"color",60,G,r<30 and (r%3+1)*9 or r<45 and 1000 or 31,{__index=G,w=1}); if r>5 then print(c,r,ok,ok and s) end end end end
