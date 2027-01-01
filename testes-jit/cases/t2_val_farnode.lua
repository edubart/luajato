-- Fields at nodes 2^23 bytes and more behind the first one of a very large table
local t={} for i=1,300000 do t["k"..i]=i end
local n=0
for j=1,8 do local k="k"..(j*12345)
  local g=load("local t=... local s=0 for i=1,3000 do s=s+t."..k.." t."..k.."=i end return s")
  print(g(t),t[k])
end
