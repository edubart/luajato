-- train 55 loop
-- arrays that start as integer zeros and become floats one after the other
-- (a relaxation with several fields per cell)
local N = 400
local u, v, p, q, w, z = {}, {}, {}, {}, {}, {}
for i = 1, N do u[i], v[i], p[i], q[i], w[i], z[i] = 0, 0, 0, 0, 0, 0 end
local function step(n, dt)
  for i = 2, n - 1 do
    local a = u[i - 1] + u[i + 1] - 2 * u[i]
    local b = v[i - 1] + v[i + 1] - 2 * v[i]
    p[i] = p[i] + a * dt - w[i] * 0.01
    q[i] = q[i] + b * dt - z[i] * 0.01
    w[i] = w[i] + (p[i] - w[i]) * dt
    z[i] = z[i] + (q[i] - z[i]) * dt
  end
  for i = 2, n - 1 do
    u[i] = u[i] + p[i] * dt + z[i] * 0.001
    v[i] = v[i] + q[i] * dt + w[i] * 0.001
  end
end
for i = 1, 60 do step(N, 1) end
u[N // 2] = 100
for i = 1, 60 do step(N, 1 / 8) end
v[N // 3] = 50.5
for r = 1, 1000 do step(N, 0.05) end
print(string.format("%.6f %.6f %.6f", u[100], v[200], p[150]))

-- Small functions called in a loop, and what a removal of 2026-12-22 nearly cost
