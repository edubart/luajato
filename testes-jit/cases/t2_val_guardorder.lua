-- A division or byte in the loop's own function needs the check that an inlined function has made
-- behind the check that it is that function.
local function one(x,k) return x%k end
local function two(x,k) return x%k+1 end
local function byt(s,i) return s:byte(i) end
local function byt2(s,i) return s:byte(i)+1 end
local function f(n,k,a,sel,skip) local r=0
  for i=1,n do if i>skip then local g=sel[i%#sel+1]; r=r+g(i,k); r=r+a//k+a%k end r=r+1 end return r end
local function f2(n,k,a,sel,skip) local r=0
  for i=1,n do if i>skip then local g=sel[1]; r=r+g(i,k); r=r+a//k end r=r+1 end return r end
local function f3(n,s,j,sel,skip) local r=0
  for i=1,n do if i>skip then local g=sel[1]; r=r+g(s,j); r=r+s:byte(j) end r=r+1 end return r end
local function f4(n,k,a,t,skip) local r=0
  for i=1,n do if i>skip then local m=t[1]; r=r+m.f(i,k); r=r+math.fmod(a,k)+a//k end r=r+1 end return r end
local function f5(n,k,a,t,skip) local r=0
  for i=1,n do if i>skip then r=r+t:m(i,k); r=r+a//k end r=r+1 end return r end
local one1,two1={one},{two}
local T={f=one,m=function(self,x,k) return x%k end}
for j=1,300 do f(20,3,100,{one,two},0) f2(20,3,100,one1,0) f3(20,"abcdef",3,{byt},0) f4(20,3,100,{T},0) f5(20,3,100,T,0) end
for _,n in ipairs{5,1000,3000} do
print(f(n,7,100,{one,two},0),f2(n,7,100,one1,0),f3(n,"abcdef",5,{byt},0),f4(n,7,100,{T},0),f5(n,7,100,T,0))
print(f(n,0,100,{one,two},n),f2(n,0,100,one1,n),f3(n,"ab",1<<40,{byt},n),f3(n,"ab",-(1<<40),{byt},n),f4(n,0,100,{T},n),f5(n,0,100,T,n))
print(pcall(f,n,0,100,{one,two},n-2)) print(pcall(f2,n,0,100,one1,n-2)) print(pcall(f5,n,0,100,T,n-2))
end
