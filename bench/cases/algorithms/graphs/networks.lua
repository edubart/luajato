-- evaluation
local M = {}
local function graph(n, undirected)
  local g =
    require(undirected and "data_structures.undirected_graph" or "data_structures.graph").new()
  for i = 1, n do
    g:add_node(i)
  end
  for i = 1, n do
    for _, step in ipairs({ 1, 7, 13, 29 }) do
      if i + step <= n then
        g:set_weight(i, i + step, 1 + (i * step) % 41)
      end
    end
  end
  return g
end
local function checksum(row)
  local s = 0
  for i, v in pairs(row) do
    s = s + i * v
  end
  return s
end
function M.dijkstra()
  return checksum(graph(160):sssp_dijkstra(1))
end
function M.bellman_ford()
  return checksum(graph(160):sssp_bellman_ford(1))
end
function M.floyd_warshall()
  local s = 0
  for i, row in pairs(graph(60):apsp_floyd_warshall()) do
    s = s + i * checksum(row)
  end
  return s
end
function M.breadth_first()
  local s = 0
  for i, d in graph(1000):nodes_breadth_first(1) do
    s = s + d * i
  end
  return s
end
function M.depth_first()
  local s, seen = 0, {}
  for i in graph(300):nodes_depth_first(1) do
    assert(not seen[i])
    seen[i] = true
    s = s + i
  end
  return s
end
function M.topological()
  local p = 0
  for i in graph(500):nodes_topological_order() do
    p = p + 1
    assert(i == p)
  end
  return p
end
function M.kosaraju()
  local g = graph(500)
  for i = 10, 500, 10 do
    g:add_edge(i, i - 9)
  end
  local comps = g:strongly_connected_components()
  for i, c in ipairs(comps) do
    for j = 1, 10 do
      assert(c[(i - 1) * 10 + j])
    end
  end
  return #comps
end
local function forest(g, n)
  assert(n == 1)
  local s = 0
  for _, _, w in g:edges() do
    s = s + w
  end
  return s
end
function M.kruskal()
  return forest(graph(300, true):msf_kruskal())
end
function M.prim()
  return forest(graph(300, true):msf_prim())
end
return M
