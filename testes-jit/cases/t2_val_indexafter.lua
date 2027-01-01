-- The index of a loop, stored in a field in each turn, is read after the loop.
local function f(T,N) for q=1,N do T.x=q end return T.x end
local T={x=1} local s=0
for i=1,3000 do s=s+f(T,3) end print(s)
local function g(T,N) local b for i=1,N do for q=1,3 do T.x=q end b=T.x end return b end
for i=1,300 do s=s+g(T,20) end print(s)
