-- a loop of an inlined function that finds no room for the names of its values ('vobopen'),
-- at its first instruction: all that came before it stays
local function f(n, b)
 local i = b
 local a1 = {p1 = b + 1, p2 = b + 2, p3 = b + 3, p4 = b + 4, p5 = b + 5, p6 = b + 6, p7 = b + 7, p8 = b + 8}
 local a2 = {p1 = b + 1, p2 = b + 2, p3 = b + 3, p4 = b + 4, p5 = b + 5, p6 = b + 6, p7 = b + 7, p8 = b + 8}
 local a3 = {p1 = b + 1, p2 = b + 2, p3 = b + 3, p4 = b + 4, p5 = b + 5, p6 = b + 6, p7 = b + 7, p8 = b + 8}
 local a4 = {p1 = b + 1, p2 = b + 2, p3 = b + 3, p4 = b + 4, p5 = b + 5, p6 = b + 6, p7 = b + 7, p8 = b + 8}
 local a5 = {p1 = b + 1, p2 = b + 2, p3 = b + 3, p4 = b + 4, p5 = b + 5, p6 = b + 6, p7 = b + 7, p8 = b + 8}
 local s = n
 repeat
  i = i + 1
  a1, a2, a3, a4, a5 = a2, a3, a4, a5, a1
  s = s + a1.p1 * i
 until i >= 3
 return s + a1.p1 + a1.p2 + a1.p3 + a1.p4 + a1.p5 + a1.p6 + a1.p7 + a1.p8 + a2.p1 + a2.p2 + a2.p3 + a2.p4 + a2.p5 + a2.p6 + a2.p7 + a2.p8 + a3.p1 + a3.p2 + a3.p3 + a3.p4 + a3.p5 + a3.p6 + a3.p7 + a3.p8 + a4.p1 + a4.p2 + a4.p3 + a4.p4 + a4.p5 + a4.p6 + a4.p7 + a4.p8 + a5.p1 + a5.p2 + a5.p3 + a5.p4 + a5.p5 + a5.p6 + a5.p7 + a5.p8
end
local r = 0
for x = 1, 20000 do
 local c1 = {q1 = x + 1, q2 = x + 2, q3 = x + 3, q4 = x + 4, q5 = x + 5, q6 = x + 6, q7 = x + 7, q8 = x + 8}
 local c2 = {q1 = x + 1, q2 = x + 2, q3 = x + 3, q4 = x + 4, q5 = x + 5, q6 = x + 6, q7 = x + 7, q8 = x + 8}
 local c3 = {q1 = x + 1, q2 = x + 2, q3 = x + 3, q4 = x + 4, q5 = x + 5, q6 = x + 6, q7 = x + 7, q8 = x + 8}
 r = r + f(x, x % 3 + 2)
 r = r + c1.q1 + c1.q2 + c1.q3 + c1.q4 + c1.q5 + c1.q6 + c1.q7 + c1.q8 + c2.q1 + c2.q2 + c2.q3 + c2.q4 + c2.q5 + c2.q6 + c2.q7 + c2.q8 + c3.q1 + c3.q2 + c3.q3 + c3.q4 + c3.q5 + c3.q6 + c3.q7 + c3.q8
end print(r)
