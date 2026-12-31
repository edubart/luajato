-- a program that loads a text again and again: its code paid each time, so that new functions
-- do not wait longer although much code was made in all.  500 turns are too few for a region
-- if they do
-- threshold: 64
-- decide: candidates 1502, compiled 1504,
local s = 0
for r = 1, 15 do
  for k = 1, 100 do
    s = s + load("local n = ...; local s = 0; for i = 1, n do s = s + i % 7 end; return s")(500)
  end
  collectgarbage()  -- (what is not freed yet counts)
end
print(s)
