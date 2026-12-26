-- fuzzgen_fields.lua: random programs whose loops read and store the same fields, items,
-- outer variables and globals in each turn, for fuzz.sh --gen fields.
-- usage: lua fuzzgen_fields.lua SEED
-- Tables have several names; stores on one way only, jumps out, new keys, other types and
-- inner loops come between.  Rules for generators: README.md.
local _, R, P, w, finish = dofile((arg[0]:match(".*/") or "") .. "_gen.lua")
local places={"o.v","o.w","q.v","q.w","a[1]","a[2]","b[1]","up","uf","_ENV.G","l.o.v","l[1].v","o[k]","a[j]"}
local function num() return P{"i","1","2","0.5","x","i*x","s","-1","3","i%7"} end
local pl={} for i=1,R(2,4) do pl[i]=P(places) end
local function ex() return P{P(pl),num(),P(pl).." "..P{"+","-","*"}.." "..num(),"("..P(pl).." % 1000)"} end
local function st(d)
  local r=R(12)
  local p=P(pl)
  if r<=5 then return p.."="..p..P{"+","-","+"}..ex()
  elseif r==6 then return p.."="..ex()
  elseif r==7 then return "s=s+"..ex()
  elseif r==8 and d<2 then return "if "..P{"i%3==0","i>n//2",P(pl).."<50","i==n-1"}.." then "..st(d+1).." end"
  elseif r==9 and d<2 then return "if "..P{"i%3==0",P(pl).."<50"}.." then "..st(d+1).." else "..st(d+1).." end"
  elseif r==10 and d<2 then return "for m=1,"..R(1,4).." do "..st(d+1).." "..st(d+1).." end"
  elseif r==11 then return P{"if s>1e6 then break end","o,q=q,o","t[i]=s","t[#t+1]=i","t['k'..i%5]=i","a=(i%9==0) and b or a","o={v=o.v,w=i}","l.o=q","j=j%2+1","if i==n-2 then "..p.."='7' end","if i==n-3 then q.w=2.5 end"}
  else return "s="..P{"(s+i)%1009","s+1","s"} end
end
local body={} for i=1,R(2,5) do body[i]=st(0) end
local head=P{"for i=1,n do","for i=n,1,-1 do","for i=1,n,2 do","local i=0 while i<n do i=i+1","local i=0 repeat i=i+1"}
local tail=head:find"repeat" and "until i>=n" or "end"
w(([[
local up,uf=1,0.5 G=3
local function f(o,q,a,b,l,k,j,n,x) local s,t=0,{} %s %s %s return s,#t end
local function sh(...) local r={} for i=1,select("#",...) do local v=select(i,...) r[i]=math.type(v)=="float" and string.format("%%.14g",v) or tostring(v) end return table.concat(r," ") end
for r=1,%d do
  local o,q,a,b={v=1,w=2},{v=3,w=%s},{1,%s},{4,5}
  if r%%4==0 then q=o end if r%%5==0 then b=a end if r%%7==0 then o.v=0.5 end
  local l={o,o=%s}
  local ok,s,t=pcall(f,o,q,a,b,l,%s,1,%d+r%%3*10,%s)
  if up~=up or math.abs(up)>1e9 then up=1 end if uf~=uf or math.abs(uf)>1e9 then uf=1 end if G~=G or math.abs(tonumber(G) or 0)>1e9 then G=1 end
  print(sh(ok,ok and s or (tostring(s):gsub("table: %%S+","T")),t,o.v,o.w,q.v,q.w,a[1],a[2],b[1],b[2],up,uf,G,l.o.v))
end]]):format(head,table.concat(body," "),tail,R(12,40),P{"4","4.5"},P{"2","2.5"},P{"q","o"},P{"'v'","'w'"},R(5,60),P{"1","0.25","2"}))
finish()
