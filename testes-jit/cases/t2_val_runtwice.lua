-- A loop's place to store is an integer first and then another one, in a list that may be the one
-- that the loop reads: what was stored is seen by the next turn.
local src = [[
return function(ts,us,m,x)
  local r,c
  for j=1,m do
    local t,u = ts[j],us[j]
    local k,s,c = 2,0,0
    for i,v in ipairs(t) do
      s = s + v
      u[k] = x
      k = 5
      c = c + 0.5
    end
    u[2] = 2
    r = s
  end
  return r
end]]
local function mku() return {1.5,2,3.5,4.5,5.5} end
local f = load(src)()
for j=1,300 do
  local ts,us={},{} for i=1,20 do ts[i]=i==1 and {1} or {} us[i]=mku() end
  local r=f(ts,us,20,0.25)
  if j%100==0 or j<3 then print(j,r,us[1][2],us[1][5]) end
end
local function al() return {1,2,3,nil,7.5} end
local ts={{1},{1},al(),al()}
print("alias",f(ts,{mku(),mku(),ts[3],ts[4]},4,0.25),ts[3][2],ts[4][5])
ts={{1},{1},al()}
print("alias",pcall(f,ts,{mku(),mku(),ts[3]},3,0.25))
