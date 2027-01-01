-- An item of a list that changes from one run of a loop to the next: its check stays where the list
-- is known, also when a list is too short or has an item of another type.
local src = [[
return function(ts,us,m,n,mt)
  local r
  for j=1,m do
    local t = ts[j]
    for i=1,n do
      local o={} us[i]=o; setmetatable(o,mt)
      t[2] = t[2]+1.5
    end
    r = t
  end
  return r
end]]
local f = load(src)()
local us={} for i=1,20 do us[i]={} end
local mt={}
for j=1,3000 do local ts={{1.5,2.5,3.5},{1.5,j+.5}}
  local r=f(ts,us,2,17,mt) ; if j%400==0 or j<3 then print(j,r[2],ts[1][2]) end end
print(pcall(f,{{1.5,2.5},{1.5,2.5},{}},us,3,5,mt))
print(pcall(f,{{1.5}},us,1,5,mt))
print(pcall(f,{{1.5,2.5},{1.5,2.5},{"x","y"}},us,3,5,mt))
local t={1.5,2.5,3}
print(pcall(f,{t},us,0,5,mt), f({t},us,1,5,mt)[2])
print(pcall(f,{{1.5,2.5},{1.5,2.5},{1}},us,3,5,mt))
print(f({{1.5,2.5},{1.5,2.5},{1,2}},us,3,5,mt)[2])
