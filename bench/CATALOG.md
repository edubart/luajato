# Workload catalog

The inventory below is for the sources shipped with this directory. See the [benchmark guide](GUIDE.md) for collecting timing data. Run `./run.sh list` for exact IDs, source paths, engine support and the training split.

## Third-party code

The selection combines packages with substantial [LuaRocks usage](https://luarocks.org/), pure Lua implementations that exercise the VM directly, and applications using the libraries together with ordinary Lua code. The links are provenance only. All modules, fixtures and license texts are local. The command line tools, applications and compilers run without installing any rocks.

### Libraries and compilers used directly

The revision column identifies the input snapshot. Some sources came through the QLua regression suite at `837f5c48`, with test harnesses and most documentation removed. Penlight is a subset. The markdown port accepts Lua 5.5 loop variables, middleclass omits `__ipairs`, and Fennel is its compiled Lua distribution. No external native LPeg or JSON module is used.

| Project | Revision | Use in this suite | License |
|:--|:--|:--|:--|
| [argparse](https://github.com/luarocks/argparse) | a5ab54f816 | [CLI construction, repeated flags, options, commands, conflicts, errors and help](cases/libraries/argparse/suite.lua) | [MIT](licenses/argparse.LICENSE.md) |
| [dkjson](https://luarocks.org/modules/dhkolf/dkjson) | [2.8-1](https://luarocks.org/dkjson-2.8-1.src.rock) | [Encoding, decoding, streaming, Unicode, pretty printing, error handling and custom types](cases/libraries/serialization/suite.lua) | [MIT](licenses/dkjson.LICENSE.md) |
| [lua-bint](https://github.com/edubart/lua-bint) | 0.7.1, 0b185bf32c | [Fixed-width integers, conversions, π, e and combinatorics](cases/libraries/bint/suite.lua), [upstream signature example](cases/libraries/bint/secp256k1_bint.lua) | [MIT](licenses/lua-bint.LICENSE.md) |
| [Penlight](https://github.com/lunarmodules/Penlight) | edd8e20557 | [Collections, comprehension, lexer, input patterns, sequences and templates](cases/libraries/penlight/) | [MIT](licenses/penlight.LICENSE.md) |
| [Lua Fun](https://github.com/luafun/luafun) | 057ede73d7 | [Lazy iterator pipelines](cases/libraries/functional/) | [MIT](licenses/luafun.LICENSE.md) |
| [lua-MessagePack](https://framagit.org/fperrad/lua-MessagePack) | a9e3b1f98e | [Packing, unpacking, streams and integer widths](cases/libraries/messagepack/) | [MIT](licenses/lua-messagepack.LICENSE.md) |
| [json.lua](https://github.com/rxi/json.lua) | dbf4b2dd2e | [Records and malformed input](cases/libraries/serialization/) | [MIT](licenses/rxi-json.LICENSE.md) |
| [inspect.lua](https://github.com/kikito/inspect.lua) | a8ca3120df | [Trees and cycles](cases/libraries/serialization/) | [MIT](licenses/inspect.LICENSE.md) |
| [Serpent](https://github.com/pkulchenko/serpent) | 139fc18263 | [Graph round trips and compact output](cases/libraries/serialization/) | [MIT](licenses/serpent.LICENSE.md) |
| [SLAXML](https://github.com/Phrogz/SLAXML) | 756ffad03d | [XML events, DOM and emission](cases/libraries/documents/) | [MIT](licenses/slaxml.LICENSE.md) |
| [markdown.lua](https://github.com/mpeterv/markdown) | 8c09109924 | [Markdown rendering](cases/libraries/documents/) | [MIT](licenses/markdown.LICENSE.md) |
| [etlua](https://github.com/leafo/etlua#license) | 8dda2e5aeb | [Compile and render HTML templates](cases/libraries/documents/) | [MIT](licenses/etlua.LICENSE.md) |
| [LuLPeg](https://github.com/pygy/LuLPeg) | f07f5be09d | [Captures and recursive grammars](cases/libraries/documents/) | [Romantic WTF](licenses/lulpeg.LICENSE.md) |
| [middleclass](https://github.com/kikito/middleclass) | 359f0e2742 | [Inheritance, mixins and dynamic dispatch](cases/libraries/game/) | [MIT](licenses/middleclass.LICENSE.md) |
| [classic](https://github.com/rxi/classic) | e5610756c9 | [Operator overloading and type checks](cases/libraries/game/) | [MIT](licenses/classic.LICENSE.md) |
| [lume](https://github.com/rxi/lume) | 98847e7812 | [Game state, animation math, text layout and memoization](cases/libraries/game/) | [MIT](licenses/lume.LICENSE.md) |
| [Fennel](https://git.sr.ht/~technomancy/fennel) | c3f18c2ecf | [Compilation, evaluation and viewing data](cases/languages/compilers/) | [MIT](licenses/fennel.LICENSE.md) |
| [Teal](https://github.com/teal-language/tl) | v0.13.2 | [Type checking, code generation and diagnostics](cases/languages/compilers/) | [MIT](licenses/teal.LICENSE.md) |
| [TheAlgorithms/Lua](https://github.com/TheAlgorithms/Lua/tree/cedc141018ad48884318fe08a6db278664b17128) | cedc141018 | [41 drivers](cases/algorithms/) covering sorting, search, graphs, containers and string distances, including a built-in sort control. Bellman–Ford parenthesizes the initial `next` to discard its second result under Lua 5.5. | [MIT](licenses/thealgorithms-lua.LICENSE.md) |

### Embedded application libraries

These workloads carry the relevant module code in the program itself. Each license page records the package and source URL.

| Project | Rock | Application | License |
|:--|:--|:--|:--|
| [30log](https://luarocks.org/30log-0.9.1-1.src.rock) | 0.9.1-1 | [layout_engine](cases/libraries/collections/layout_engine.lua) | [MIT](licenses/30log.LICENSE.md) |
| [api7-lua-tinyyaml](https://luarocks.org/api7-lua-tinyyaml-0.4.4-0.src.rock) | 0.4.4-0 | [deployment_tinyyaml](cases/libraries/data/deployment_tinyyaml.lua) | [MIT](licenses/api7-lua-tinyyaml.LICENSE.md) |
| [binaryheap](https://luarocks.org/binaryheap-0.4-1.src.rock) | 0.4-1 | [emergency_ward](cases/libraries/collections/emergency_ward.lua) | [MIT/X11](licenses/binaryheap.LICENSE.md) |
| [binser](https://luarocks.org/binser-0.0-8.src.rock) | 0.0-8 | [savegame_binser](cases/libraries/data/savegame_binser.lua) | [MIT](licenses/binser.LICENSE.md) |
| [date](https://luarocks.org/date-2.2.1-2.src.rock) | 2.2.1-2 | [timesheet_date](cases/libraries/tools/timesheet_date.lua) | [MIT](licenses/date.LICENSE.md) |
| [delaunay](https://luarocks.org/delaunay-0.1-1.src.rock) | 0.1-1 | [terrain_mesh](cases/libraries/math/terrain_mesh.lua) | [MIT](licenses/delaunay.LICENSE.md) |
| [ftcsv](https://luarocks.org/ftcsv-1.5.0-1.src.rock) | 1.5.0-1 | [sales_ftcsv](cases/libraries/data/sales_ftcsv.lua) | [MIT](licenses/ftcsv.LICENSE.md) |
| [jumper](https://luarocks.org/jumper-1.8.1-1.src.rock) | 1.8.1-1 | [warehouse_routing](cases/libraries/math/warehouse_routing.lua) | [MIT](licenses/jumper.LICENSE.md) |
| [libdeflate](https://luarocks.org/libdeflate-1.0.2-1.src.rock) | 1.0.2-1 | [archive_libdeflate](cases/libraries/data/archive_libdeflate.lua) | [zlib](licenses/libdeflate.LICENSE.md) |
| [luaparse](https://luarocks.org/luaparse-0.1.1-1.src.rock) | 0.1.1-1 | [linter_luaparse](cases/libraries/tools/linter_luaparse.lua) | [MIT](licenses/luaparse.LICENSE.md) |
| [lunajson](https://luarocks.org/lunajson-1.2.3-1.src.rock) | 1.2.3-1 | [orders_lunajson](cases/libraries/data/orders_lunajson.lua) | [MIT](licenses/lunajson.LICENSE.md) |
| [lustache](https://luarocks.org/lustache-1.3-1.src.rock) | 1.3-1 | [invoices_lustache](cases/libraries/tools/invoices_lustache.lua) | [MIT](licenses/lustache.LICENSE.md) |
| [moses](https://luarocks.org/moses-2.1.0-1.src.rock) | 2.1.0-1 | [sales_moses](cases/libraries/collections/sales_moses.lua) | [MIT](licenses/moses.LICENSE.md) |
| [router](https://luarocks.org/router-2.1-0.src.rock) | 2.1-0 | [api_gateway](cases/libraries/tools/api_gateway.lua) | [MIT](licenses/router.lua.LICENSE.md) |
| [sha1](https://luarocks.org/sha1-0.6.0-1.src.rock) | 0.6.0-1 | [repository_sha1](cases/libraries/math/repository_sha1.lua) | [MIT](licenses/sha1.LICENSE.md) |
| [tableshape](https://luarocks.org/tableshape-2.8.0-1.src.rock) | 2.8.0-1 | [order_validation](cases/libraries/tools/order_validation.lua) | [MIT](licenses/tableshape.LICENSE.md) |
| [xml2lua](https://luarocks.org/xml2lua-1.7-0.src.rock) | 1.7-0 | [tracks_xml2lua](cases/libraries/data/tracks_xml2lua.lua) | [MIT](licenses/xml2lua.LICENSE.md) |

## Benchmark sources and adaptations

These are in-process workloads on local, deterministic inputs. They use our validation, sizes and timing protocol. Their results are specific to this suite. They cannot be entered as upstream suite scores.

| Source | Adopted workloads | Changes and notices |
|:--|:--|:--|
| [Are We Fast Yet, Lua](https://github.com/smarr/are-we-fast-yet/tree/18be3568b637d26f84fb6b2d2aa108436cd7cfb9/benchmarks/Lua) | [Bounce, CD collision detector, DeltaBlue, JSON, List, Permute, Queens, Storage, Towers](cases/classic/awfy/) | François Perrad's ports, SOM and benchmark base. Retain the upstream self-checks. One implementation per workload uses SOM's bit adapter in place of duplicate Lua-version helpers. [Notices](licenses/are-we-fast-yet.LICENSE.md) |
| [Luau benchmark collection](https://github.com/luau-lang/luau/tree/658989e5a686c2983fc47bbf28c20a4733aef232/bench/tests/sunspider) | [SunSpider 3D cube, morph, raytrace, control-flow recursion, Fannkuch, CORDIC, partial sums and object-oriented n-body](cases/classic/sunspider/) | Use the checked Lua functions without the Luau driver. Adapt compound assignments, powers and logical shifts. [Luau](licenses/luau.LICENSE.md), [Apple 3D](licenses/sunspider-3d.LICENSE.md), [CORDIC](licenses/sunspider-cordic.LICENSE.md) |
| [Computer Language Benchmarks Game](https://benchmarksgame-team.pages.debian.net/benchmarksgame/) | [Binary trees, fannkuch-redux, k-nucleotide, Mandelbrot, n-body, spectral norm, FASTA, regex-redux, reverse complement](cases/classic/shootout/) and [π digits](cases/libraries/bint/suite.lua) | [Game notice](licenses/benchmarks-game.LICENSE.md) for n-body and spectral norm. Other implementations follow task descriptions. Sequence cases use synthetic text, Lua pattern searches and in-memory output. The spigot stops at 45 verified digits. |
| [SciMark 2.0](https://math.nist.gov/scimark2/about.html) and [Lua SciMark](https://luajit.org/download/scimark.lua) | [FFT, SOR, LU, sparse matrix-vector and Monte Carlo](cases/classic/scimark/) | Lua tables, short inputs and checksums. Monte Carlo is a new adaptation of the disk integration with the same generator family. [Mike Pall's notice](licenses/lua-scimark.LICENSE.md) |
| [V8 and Octane](https://chromium.github.io/octane/) and [AWFY](https://github.com/smarr/are-we-fast-yet) | [Richards and Havlak](cases/classic/object/), [Splay](cases/classic/ports/), DeltaBlue above | Project implementations of scheduler, graph recognition and tree operations. Splay uses a deterministic access stream. Havlak follows Hundt's loop recognition algorithm. |
| [Lua benchmarking](https://github.com/softdevteam/lua_benchmarking), [Lua Benchmarks](https://github.com/Jipok/Lua-Benchmarks), [Kostya](https://github.com/kostya/benchmarks) | [Array3D and matrix multiplication](cases/numeric/linear/), [Chameneos, Brainfuck, Base64, Collatz and coroutine sieve](cases/classic/ports/), [coroutine ring](cases/runtime/fibers/) | Independently implemented styles of those tasks. Chameneos models the color transitions directly. The Brainfuck interpreter runs a fixed arithmetic program. |
| [Python performance suite](https://pyperformance.readthedocs.io/benchmarks.html), historical Shootout and language benchmark idioms | [Ackermann, Tak, n-queens, tree traversal, Life, pancake sort, histogram, word frequency](cases/classic/ports/), [Fibonacci](cases/runtime/control/fib.lua), [fixpoint factorial](cases/runtime/calls/), [sieve](cases/numeric/discrete/sieve.lua) | Original Lua implementations. The bitset versions exercise native integer operations separately. |
| [Luau GC and microbenchmarks](https://github.com/luau-lang/luau/tree/658989e5a686c2983fc47bbf28c20a4733aef232/bench) | [Boehm-style trees and tree pruning](cases/runtime/memory/), [protected calls](cases/runtime/calls/), [iteration](cases/runtime/iteration/), [insertion and lookup](cases/stdlib/tables/) | Workload ideas, independently written in Lua. |
| TheAlgorithms/Lua | [Dijkstra, Bellman–Ford, Floyd–Warshall, BFS, DFS, topological sorting, Kosaraju, Prim and Kruskal](cases/algorithms/graphs/networks.lua), [sorting and selection](cases/algorithms/sorting/ordering.lua), [queues, heaps, maps, sets, trees and range queries](cases/algorithms/structures/containers.lua), [coin change, intervals and knapsack](cases/algorithms/search/optimization.lua), [edit distances](cases/algorithms/text/distance.lua) | Original drivers on the [local algorithm modules](cases/algorithms/_lib/src/). All individual names appear below. |
| [PolyBench/C](https://www.cs.colostate.edu/~pouchet/software/polybench/) | [ATAX, BiCG, GESUMMV, GEMVER, SYR2K, TRMM, DOITGEN, correlation, Gram–Schmidt, Durbin, Seidel 2D, FDTD 2D and triangular solve](cases/classic/polybench/kernels.lua) | Original Lua kernels with dense tables, independent data, algebraic checks and rounded reductions. |
| [NAS Parallel Benchmarks](https://www.nas.nasa.gov/software/npb.html) | [Gaussian pairs, integer ranking, conjugate gradients and multigrid](cases/classic/nas/kernels.lua) | Serial workload ideas from EP, IS, CG and MG. The sparse system has a known solution, and a one-dimensional V-cycle solves a Dirichlet boundary problem. |
| [Gabriel and R7RS benchmarks](https://www.larcenists.org/benchmarksAboutR7.html), [Octane](https://chromium.github.io/octane/) | [List Takeuchi, CPS Takeuchi, recursive halving, destructive splicing, permutation lists, lazy triples, cyclic equality and triangular solitaire](cases/classic/scheme/lists.lua), [Earley, Boyer, partial evaluation and maze creation](cases/classic/scheme/symbolic.lua) | Original Lua versions. Earley recognizes ambiguous sums. Boyer rewrites Boolean terms and checks assignments exhaustively. Takeuchi variants exercise pair traversal and continuation closures. |
| [Dhrystone in LLVM](https://github.com/llvm/llvm-test-suite/tree/main/SingleSource/Benchmarks/Dhrystone), [Netlib Whetstone](https://netlib.org/benchmark/), [CoreMark](https://github.com/eembc/coremark) | [Record operations, floating-point module mix, decimal recognizer and linked list merging](cases/classic/embedded/mixed.lua) | Independently written Lua analogues of selected workload patterns. They do not generate DMIPS, MWIPS or CoreMark scores. |
| [Netlib](https://netlib.org/benchmark/), [STREAM](https://www.cs.virginia.edu/stream/ref.html) | [LINPACK-style solve, Livermore-style hydro fragment and recurrence, STREAM-style copy, scale, add and triad](cases/classic/embedded/vectors.lua) | The solve verifies a known solution using pivoting and back substitution. The four vector operations form one cache-resident Lua workload and do not measure sustained memory bandwidth. |
| [CMU parallel algorithms library](https://www.cs.cmu.edu/~scandal/nesl/algorithms.html) | [List ranking, prefix scan, bitonic sorting, merge by rank, KMP matching, maximal independent set and connected components](cases/classic/sequences/primitives.lua) | Original sequential Lua implementations of sequence, string and graph tasks, including pointer jumping and simultaneous updates. |
| [JetStream](https://browserbench.org/JetStream2.2/in-depth.html), [Octane](https://chromium.github.io/octane/) and SunSpider | [Tag cloud, packed source expansion, address matching and Navier–Stokes](cases/classic/dynamic/web.lua) | Generate HTML from local records, replace numeric tokens, match synthetic addresses and run a small velocity projection simulation. |
| [pyperformance](https://pyperformance.readthedocs.io/benchmarks.html) | [Deep copy, floating-point points, chaos game, telco, logging and decision graph](cases/classic/dynamic/scripting.lua) | Lua adaptations use shared graph references, point objects, a triangular gasket, fixed-point billing, filtered sinks and expected-cost minimization. |
| [Historical Computer Language Shootout](https://dada.perl.it/shootout/) | [Reverse file, spelling, word counts, hexadecimal keys, hash merging, moments, method calls, object instantiation and exceptions](cases/classic/historical/shootout.lua) | Original implementations with in-memory text and deterministic records. |

### Earlier QLua programs

The following programs were adapted from QLua `837f5c48`. The **programs**, **more**, **apps**, **judge** and **exam** sets use the small workload size carried in each header. The **loops** cases were separated into named files with outer work counts divided by 20 to keep feedback fast and limit their weight during PGO. The signature example shares one lua-bint module with the other big-integer cases. No earlier benchmark directory is needed.

- **programs** (32) — array3d, bigint, binarytrees, calendar, coroutines, customer_segments, fannkuch, fft, fib, fish_school, funcs, havlak, json, knucleotide, lu, mandelbrot, matmul, matrixlib, minivm, motor_tuning, nbody, peak_fit, photo_filter, raytrace, richards, sha256, sieve, sor, sort, sparse, spectralnorm, strings.
- **more** (30) — adaptive_quadrature, adpcm_codec, dancing_links, delaunay, frame_checksums, jacobi_eigen, jpeg_blocks, kd_tree, lehmer_codes, lru_sessions, markdown_html, max_flow, ordered_map, pitch_detect, queue_simulation, ray_spheres, record_queries, regex_automata, sandpile, scheme_closures, sensor_stats, simplex_lp, spreadsheet, sudoku_propagate, symbolic_derivatives, time_warping, trie_spelling, tsp_annealing, uart_decoder, widget_layout.
- **apps** (35) — api_gateway, archive_libdeflate, build_tool, chat_bot, claims_rules, deployment_tinyyaml, dungeon_crawl, editor_session, emergency_ward, gaussian_mixture, invoices_lustache, layout_engine, linter_luaparse, logic_simulator, material_planning, mod_loader, order_validation, orders_lunajson, packet_capture, radio_protocol, repository_sha1, sales_ftcsv, sales_moses, savegame_binser, scene_renderer, secp256k1_bint, stock_ledger, terrain_mesh, timesheet_date, tracks_xml2lua, truss_design, tune_synth, warehouse_routing, watershed, web_backend.
- **judge** (24) — access_log_report, bridge_truss, bus_routes, calc_script, clinical_trial, config_diff, flight_distances, heartbeat_filter, house_price_trees, job_scheduler, json_roundtrip, land_parcels, loan_book, newsletter_templates, number_facts, pool_table, reactor_kinetics, satellite_passes, session_caches, shop_events, text_layout, tiny_renderer, trick_cards, warehouse_picker.
- **exam** (20) — access_report, asteroid_ephemeris, club_ledger, dice_battle, discount_rules, epidemic_ages, herd_genetics, irrigation, little_lisp, lottery_syndicate, mail_sorter, milling_path, page_layout, restaurant_evening, room_acoustics, save_game, tide_passage, tile_cache, tomography, tram_routes.
- **loops** (59) — accfield, altcall, altcallee, babs, bestscore, bfloor, bminint, bminmax, byname, bytesum, callkinds, config, eithersum, emptylen, fewafter, fieldbits, fieldsafter, fieldvar, flags, floatbits, gcount, gcount5, glast, globals, gridrows, gtotal, halfbits, hist, horner, lenbound, link, matmix, midfloat, minmem, mixedarr, mixedflags, mixedsum, nest5, nested, oneafter, onemixed, phases, piecewise, points, popcount, records, recstep, regsfull, ring, seen, stack, trig, twofun, twolevel, upscale, weights, xorshift, zerofields, zeroinit.

### Integrated workloads

The following 40 workloads are original Lua implementations with generated inputs. Each case constructs fresh mutable state. Their invariants check the resulting data structures, compare two implementations, replay operations or verify known results.

| Origin | Workloads | Scope |
|:--|:--|:--|
| [PARSEC](https://www.cs.princeton.edu/research/techreps/504) and [P3ARSEC](https://github.com/ParaGroup/p3arsec) | [Streamcluster, image similarity (Ferret), frequent itemsets (Freqmine), record deduplication and Black-Scholes](cases/applications/throughput/batches.lua) | Single-threaded analogues using weighted online centroids, regional histograms, vertical posting lists, exact record interning and numerical quadrature. |
| [DaCapo](https://dacapobench.sourceforge.net/benchmarks.html) and [SPECjvm2008](https://www.spec.org/osg/jvm2008/) | [XML report transformation and object streams](cases/applications/throughput/records.lua) | Inspired by Xalan and serialization tasks. A restricted XML feed groups records into HTML sections. A separate binary graph round trip checks cycles and shared objects. |
| Original storage and search exercises | [Version histories, compaction, transaction undo, column scans and slotted pages](cases/applications/storage/engine.lua), [phrase and trigram indexes, facets, sharded ranking and prefix suggestions](cases/applications/search/indexes.lua) | In-memory queries and updates with consistency checks. |
| Original simulation exercises | [Entity systems, rail dispatch, conveyor merges, contact resolution and actor mailboxes](cases/applications/simulation/worlds.lua) | Actor scheduling and interacting mutable systems with inventory, ordering and conservation checks. |
| Original workbench exercises | [Keyed views, style cascading and outline scrolling](cases/applications/workbench/panels.lua), [incremental highlighting, replica merging and plugin resolution](cases/applications/workbench/tools.lua) | Retained state, edit replay, invalidation, backtracking and conflict resolution. |
| Original language exercises | [Compiler passes and linking](cases/languages/toolchain/backend.lua), [sequence tagging, parse forests and segmentation](cases/languages/grammars/recognition.lua), [type unification, ancestor rules and nested records](cases/languages/grammars/constraints.lua) | Compiler and grammar workloads with reference evaluation, fixed-point checks, round trips and explicit failure cases. |

### JIT and VM stress cases

These 63 original workloads use generated inputs and require no third-party modules. They check observable behavior such as object identity, ordering of writes, exact integer types, resource cleanup and survival of reachable objects. The number of calls in a case is independent of the timing harness's repetition count.

| Area | Split | What to compare |
|:--|:--|:--|
| [Hot inner loops](cases/runtime/hotpaths/loops.lua) | Train | Track how loop performance changes when the enclosing function gets compiled. In particular, compare captured comparators, scans with early restarts and loops with changing step signs. |
| [Lookup sites](cases/runtime/inlinecache/sites.lua) | Holdout, 3 train | Vary the number of shapes at a field read, then return to a single shape. Look for repeated guard failures when a parent, operator or inherited binding changes. |
| [Stack frames](cases/runtime/frames/stack.lua) | Train | Compare open upvalues, recursive suspension, protected callbacks, variable return counts and register pressure. Check for stack growth, spills and interpreter fallbacks. |
| [Object lifetimes](cases/runtime/lifetimes/graphs.lua) | Evaluation | Follow retained objects across coroutine suspension, cache eviction and closure revocation. Several cases request full collections to check reachability. Their CPU times include that work. |
| [Aliasing](cases/runtime/aliases/stores.lua) | Train | Look for invalid load elimination around callbacks, shared upvalues, overlapping indices and rare escapes. Check the observed read-after-write values before interpreting speedups. |
| [Numeric boundaries](cases/lua55/exactness/boundaries.lua) | Evaluation | Check integer and binary64 comparisons near 2⁵³, key canonicalization, exceptional values, signed overflow, shifts and numeric loop bounds. Assumes 64-bit Lua integers and double-precision floats. |
| [Scope exits](cases/lua55/unwinding/scopes.lua) | Train | Follow close handlers through yielding, cancellation, jumps and nested errors. Verify preserved return values, including Lua 5.5 named varargs. |

### Additional library workloads

Twenty-seven further original drivers use the bundled versions listed above. They cover [argparse toolchains and completion generation](cases/libraries/argparse/toolchain.lua), [XML filtering, notices, HTML components and PEG logs](cases/libraries/documents/reports.lua), [Penlight shipment, inventory and settings workflows](cases/libraries/penlight/workflows.lua), [JSON interchange, patch semantics, exception recovery, inspect and Serpent](cases/libraries/serialization/interchange.lua), [Lua Fun log and pagination pipelines](cases/libraries/functional/pipelines.lua) and [lume, classic and middleclass game simulation](cases/libraries/game/simulation.lua). All inputs are generated locally. The game simulations belong to evaluation. The functional pipelines belong to the development holdout, but for two that guided changes.

## Supplemental application sessions

The [session drivers](sessions/scenarios.lua) are original synthetic applications outside the primary index. They reuse the library sources and licenses listed above and never enter PGO training. The [session protocol](sessions/README.md) describes the inputs, independent checks, matched controls and dispatch variants.

| Application | Dependencies | Workload |
|:--|:--|:--|
| checkout | dkjson | Decode changing carts and update a customer ledger |
| simulation | middleclass, lume | Evolve vehicle state across different classes and method targets |
| storefront | etlua | Render pages with a bounded template cache |
| inventory | SLAXML | Apply changing XML movement records to stock balances |

The [longitudinal panels](longitudinal/panel.tsv), [paired evaluation](paired/README.md), threshold overrides, [dispatch profiles](diversity/README.md) and alternate seeds reuse existing workload IDs. The [methodology](METHODOLOGY.md) lists the design references separately from adopted code.

## Complete index

756 cases across 82 areas. 532 training, 106 development holdout and 118 evaluation cases. The superscript ⁵ marks 100 Lua 5.5 cases. Cases with ᵇ also run on LuaJIT builds supporting bitwise operator syntax. Each link opens the source for that workload.

### algorithms

**graphs** (13)

- train — [`delaunay`](cases/algorithms/graphs/delaunay.lua), [`kd_tree`](cases/algorithms/graphs/kd_tree.lua), [`max_flow`](cases/algorithms/graphs/max_flow.lua), [`tsp_annealing`](cases/algorithms/graphs/tsp_annealing.lua)
- evaluation — [`bellman_ford`](cases/algorithms/graphs/networks.lua), [`breadth_first`](cases/algorithms/graphs/networks.lua), [`depth_first`](cases/algorithms/graphs/networks.lua), [`dijkstra`](cases/algorithms/graphs/networks.lua), [`floyd_warshall`](cases/algorithms/graphs/networks.lua), [`kosaraju`](cases/algorithms/graphs/networks.lua), [`kruskal`](cases/algorithms/graphs/networks.lua), [`prim`](cases/algorithms/graphs/networks.lua), [`topological`](cases/algorithms/graphs/networks.lua)

**search** (6)

- train — [`dancing_links`](cases/algorithms/search/dancing_links.lua), [`sudoku_propagate`](cases/algorithms/search/sudoku_propagate.lua), [`trie_spelling`](cases/algorithms/search/trie_spelling.lua)
- holdout — [`coin_change`](cases/algorithms/search/optimization.lua), [`intervals`](cases/algorithms/search/optimization.lua), [`knapsack`](cases/algorithms/search/optimization.lua)

**sorting** (15)

- train — [`binary_search`](cases/algorithms/sorting/ordering.lua), [`bubble`](cases/algorithms/sorting/ordering.lua), [`builtin`](cases/algorithms/sorting/ordering.lua), [`counting`](cases/algorithms/sorting/ordering.lua), [`heap`](cases/algorithms/sorting/ordering.lua), [`insertion`](cases/algorithms/sorting/ordering.lua), [`linear_search`](cases/algorithms/sorting/ordering.lua), [`median_of_medians`](cases/algorithms/sorting/ordering.lua), [`merge`](cases/algorithms/sorting/ordering.lua), [`quickselect`](cases/algorithms/sorting/ordering.lua), [`radix`](cases/algorithms/sorting/ordering.lua), [`selection`](cases/algorithms/sorting/ordering.lua), [`sort`](cases/algorithms/sorting/sort.lua), [`stable`](cases/algorithms/sorting/ordering.lua), [`three_way`](cases/algorithms/sorting/ordering.lua)

**structures** (17)

- train — [`array_stack`](cases/algorithms/structures/containers.lua), [`bst`](cases/algorithms/structures/containers.lua), [`btree`](cases/algorithms/structures/containers.lua), [`deque`](cases/algorithms/structures/containers.lua), [`disjoint_set`](cases/algorithms/structures/containers.lua), [`double_ended_array`](cases/algorithms/structures/containers.lua), [`linked_queue`](cases/algorithms/structures/containers.lua), [`linked_stack`](cases/algorithms/structures/containers.lua), [`lru_sessions`](cases/algorithms/structures/lru_sessions.lua), [`ordered_map`](cases/algorithms/structures/ordered_map.lua), [`prefix_ranges`](cases/algorithms/structures/containers.lua), [`priority_queue`](cases/algorithms/structures/containers.lua), [`queue_simulation`](cases/algorithms/structures/queue_simulation.lua), [`record_queries`](cases/algorithms/structures/record_queries.lua), [`running_median`](cases/algorithms/structures/containers.lua), [`segment_tree`](cases/algorithms/structures/containers.lua), [`sorted_vector`](cases/algorithms/structures/containers.lua)

**text** (6)

- train — [`json`](cases/algorithms/text/json.lua), [`markdown_html`](cases/algorithms/text/markdown_html.lua), [`regex_automata`](cases/algorithms/text/regex_automata.lua), [`strings`](cases/algorithms/text/strings.lua)
- holdout — [`hamming`](cases/algorithms/text/distance.lua), [`levenshtein`](cases/algorithms/text/distance.lua)

### applications

**business** (12)

- train — [`claims_rules`](cases/applications/business/claims_rules.lua), [`material_planning`](cases/applications/business/material_planning.lua), [`restaurant_evening`](cases/applications/business/restaurant_evening.lua), [`stock_ledger`](cases/applications/business/stock_ledger.lua), [`warehouse_picker`](cases/applications/business/warehouse_picker.lua)
- holdout — [`club_ledger`](cases/applications/business/club_ledger.lua), [`discount_rules`](cases/applications/business/discount_rules.lua), [`house_price_trees`](cases/applications/business/house_price_trees.lua), [`loan_book`](cases/applications/business/loan_book.lua), [`lottery_syndicate`](cases/applications/business/lottery_syndicate.lua), [`shop_events`](cases/applications/business/shop_events.lua), [`tram_routes`](cases/applications/business/tram_routes.lua)

**engineering** (22)

- train — [`gaussian_mixture`](cases/applications/engineering/gaussian_mixture.lua), [`logic_simulator`](cases/applications/engineering/logic_simulator.lua), [`milling_path`](cases/applications/engineering/milling_path.lua), [`radio_protocol`](cases/applications/engineering/radio_protocol.lua), [`truss_design`](cases/applications/engineering/truss_design.lua), [`watershed`](cases/applications/engineering/watershed.lua)
- holdout — [`asteroid_ephemeris`](cases/applications/engineering/asteroid_ephemeris.lua), [`bridge_truss`](cases/applications/engineering/bridge_truss.lua), [`bus_routes`](cases/applications/engineering/bus_routes.lua), [`clinical_trial`](cases/applications/engineering/clinical_trial.lua), [`epidemic_ages`](cases/applications/engineering/epidemic_ages.lua), [`flight_distances`](cases/applications/engineering/flight_distances.lua), [`heartbeat_filter`](cases/applications/engineering/heartbeat_filter.lua), [`herd_genetics`](cases/applications/engineering/herd_genetics.lua), [`irrigation`](cases/applications/engineering/irrigation.lua), [`land_parcels`](cases/applications/engineering/land_parcels.lua), [`number_facts`](cases/applications/engineering/number_facts.lua), [`reactor_kinetics`](cases/applications/engineering/reactor_kinetics.lua), [`room_acoustics`](cases/applications/engineering/room_acoustics.lua), [`satellite_passes`](cases/applications/engineering/satellite_passes.lua), [`tide_passage`](cases/applications/engineering/tide_passage.lua), [`tomography`](cases/applications/engineering/tomography.lua)

**games** (8)

- train — [`dungeon_crawl`](cases/applications/games/dungeon_crawl.lua), [`scene_renderer`](cases/applications/games/scene_renderer.lua), [`tune_synth`](cases/applications/games/tune_synth.lua)
- holdout — [`dice_battle`](cases/applications/games/dice_battle.lua), [`pool_table`](cases/applications/games/pool_table.lua), [`save_game`](cases/applications/games/save_game.lua), [`tiny_renderer`](cases/applications/games/tiny_renderer.lua), [`trick_cards`](cases/applications/games/trick_cards.lua)

**pipelines** (6)

- train — [`genome_assembly`](cases/applications/pipelines/genome_assembly.lua)
- evaluation — [`event_bus`](cases/applications/pipelines/streams.lua), [`rate_limit`](cases/applications/pipelines/streams.lua), [`sessionize`](cases/applications/pipelines/streams.lua), [`top_products`](cases/applications/pipelines/streams.lua), [`windowed_join`](cases/applications/pipelines/streams.lua)

**search** (5)

- train — [`facet_counts`](cases/applications/search/indexes.lua), [`phrase_postings`](cases/applications/search/indexes.lua), [`promoted_completions`](cases/applications/search/indexes.lua), [`sharded_ranking`](cases/applications/search/indexes.lua), [`trigram_updates`](cases/applications/search/indexes.lua)

**simulation** (5)

- train — [`actor_mailboxes`](cases/applications/simulation/worlds.lua), [`binned_contacts`](cases/applications/simulation/worlds.lua), [`conveyor_merge`](cases/applications/simulation/worlds.lua), [`entity_systems`](cases/applications/simulation/worlds.lua), [`rail_dispatch`](cases/applications/simulation/worlds.lua)

**storage** (5)

- train — [`column_scan`](cases/applications/storage/engine.lua), [`run_compaction`](cases/applications/storage/engine.lua), [`slotted_pages`](cases/applications/storage/engine.lua), [`undo_log`](cases/applications/storage/engine.lua), [`version_store`](cases/applications/storage/engine.lua)

**systems** (19)

- train — [`build_tool`](cases/applications/systems/build_tool.lua), [`chat_bot`](cases/applications/systems/chat_bot.lua), [`editor_session`](cases/applications/systems/editor_session.lua), [`mod_loader`](cases/applications/systems/mod_loader.lua), [`packet_capture`](cases/applications/systems/packet_capture.lua), [`web_backend`](cases/applications/systems/web_backend.lua)
- holdout — [`access_log_report`](cases/applications/systems/access_log_report.lua), [`access_report`](cases/applications/systems/access_report.lua), [`calc_script`](cases/applications/systems/calc_script.lua), [`config_diff`](cases/applications/systems/config_diff.lua), [`job_scheduler`](cases/applications/systems/job_scheduler.lua), [`json_roundtrip`](cases/applications/systems/json_roundtrip.lua), [`little_lisp`](cases/applications/systems/little_lisp.lua), [`mail_sorter`](cases/applications/systems/mail_sorter.lua), [`newsletter_templates`](cases/applications/systems/newsletter_templates.lua), [`page_layout`](cases/applications/systems/page_layout.lua), [`session_caches`](cases/applications/systems/session_caches.lua), [`text_layout`](cases/applications/systems/text_layout.lua), [`tile_cache`](cases/applications/systems/tile_cache.lua)

**throughput** (7)

- evaluation — [`black_scholes`](cases/applications/throughput/batches.lua), [`frequent_itemsets`](cases/applications/throughput/batches.lua), [`image_similarity`](cases/applications/throughput/batches.lua), [`object_stream`](cases/applications/throughput/records.lua), [`record_dedup`](cases/applications/throughput/batches.lua), [`streamcluster`](cases/applications/throughput/batches.lua), [`xml_transform`](cases/applications/throughput/records.lua)

**workbench** (6)

- evaluation — [`incremental_lexing`](cases/applications/workbench/tools.lua), [`keyed_reconcile`](cases/applications/workbench/panels.lua), [`outline_view`](cases/applications/workbench/panels.lua), [`plugin_resolution`](cases/applications/workbench/tools.lua), [`replica_merge`](cases/applications/workbench/tools.lua), [`style_cascade`](cases/applications/workbench/panels.lua)

### classic

**awfy** (9)

- train — [`bounce`](cases/classic/awfy/bounce.lua), [`cd`](cases/classic/awfy/cd.lua), [`deltablue`](cases/classic/awfy/deltablue.lua), [`json`](cases/classic/awfy/json.lua), [`list`](cases/classic/awfy/list.lua), [`permute`](cases/classic/awfy/permute.lua), [`queens`](cases/classic/awfy/queens.lua), [`storage`](cases/classic/awfy/storage.lua), [`towers`](cases/classic/awfy/towers.lua)

**dynamic** (10)

- train — [`addresses`](cases/classic/dynamic/web.lua), [`chaos_game`](cases/classic/dynamic/scripting.lua), [`deepcopy`](cases/classic/dynamic/scripting.lua), [`float_points`](cases/classic/dynamic/scripting.lua), [`logging`](cases/classic/dynamic/scripting.lua), [`mdp_battle`](cases/classic/dynamic/scripting.lua), [`navier_stokes`](cases/classic/dynamic/web.lua), [`tag_cloud`](cases/classic/dynamic/web.lua), [`telco`](cases/classic/dynamic/scripting.lua), [`unpack_code`](cases/classic/dynamic/web.lua)

**embedded** (8)

- train — [`dhrystone_records`](cases/classic/embedded/mixed.lua), [`first_recurrence`](cases/classic/embedded/vectors.lua), [`hydro_fragment`](cases/classic/embedded/vectors.lua), [`linked_merge`](cases/classic/embedded/mixed.lua), [`linpack_solve`](cases/classic/embedded/vectors.lua), [`number_state_machine`](cases/classic/embedded/mixed.lua), [`stream_cycle`](cases/classic/embedded/vectors.lua), [`whetstone_math`](cases/classic/embedded/mixed.lua)

**historical** (9)

- holdout — [`exceptions`](cases/classic/historical/shootout.lua), [`hash_access`](cases/classic/historical/shootout.lua), [`merge_hashes`](cases/classic/historical/shootout.lua), [`method_calls`](cases/classic/historical/shootout.lua), [`moments`](cases/classic/historical/shootout.lua), [`object_instantiation`](cases/classic/historical/shootout.lua), [`reversefile`](cases/classic/historical/shootout.lua), [`spellcheck`](cases/classic/historical/shootout.lua), [`word_count`](cases/classic/historical/shootout.lua)

**nas** (4)

- evaluation — [`conjugate_gradient`](cases/classic/nas/kernels.lua), [`gaussian_pairs`](cases/classic/nas/kernels.lua), [`integer_rank`](cases/classic/nas/kernels.lua), [`multigrid`](cases/classic/nas/kernels.lua)

**object** (2)

- train — [`havlak`](cases/classic/object/havlak.lua), [`richards`](cases/classic/object/richards.lua)

**polybench** (13)

- train — [`atax`](cases/classic/polybench/kernels.lua), [`bicg`](cases/classic/polybench/kernels.lua), [`correlation`](cases/classic/polybench/kernels.lua), [`doitgen`](cases/classic/polybench/kernels.lua), [`durbin`](cases/classic/polybench/kernels.lua), [`fdtd_2d`](cases/classic/polybench/kernels.lua), [`gemver`](cases/classic/polybench/kernels.lua), [`gesummv`](cases/classic/polybench/kernels.lua), [`gram_schmidt`](cases/classic/polybench/kernels.lua), [`seidel_2d`](cases/classic/polybench/kernels.lua), [`syr2k`](cases/classic/polybench/kernels.lua), [`trisolv`](cases/classic/polybench/kernels.lua), [`trmm`](cases/classic/polybench/kernels.lua)

**ports** (14)

- train — [`ackermann`](cases/classic/ports/suite.lua), [`tak`](cases/classic/ports/suite.lua)
- holdout — [`base64`](cases/classic/ports/suite.lua), [`binary_search_tree`](cases/classic/ports/suite.lua), [`brainfuck`](cases/classic/ports/suite.lua), [`chameneos`](cases/classic/ports/suite.lua), [`collatz`](cases/classic/ports/suite.lua), [`coroutine_sieve`](cases/classic/ports/suite.lua), [`histogram`](cases/classic/ports/suite.lua), [`life`](cases/classic/ports/suite.lua), [`nqueens`](cases/classic/ports/suite.lua), [`pancake_sort`](cases/classic/ports/suite.lua), [`splay`](cases/classic/ports/suite.lua), [`word_frequency`](cases/classic/ports/suite.lua)

**scheme** (12)

- train — [`takl`](cases/classic/scheme/lists.lua)
- holdout — [`boyer`](cases/classic/scheme/symbolic.lua), [`cpstak`](cases/classic/scheme/lists.lua), [`destructive_splice`](cases/classic/scheme/lists.lua), [`divrec`](cases/classic/scheme/lists.lua), [`earley`](cases/classic/scheme/symbolic.lua), [`equal_cycles`](cases/classic/scheme/lists.lua), [`lazy_triples`](cases/classic/scheme/lists.lua), [`maze`](cases/classic/scheme/symbolic.lua), [`mperm`](cases/classic/scheme/lists.lua), [`partial_evaluation`](cases/classic/scheme/symbolic.lua), [`triangl`](cases/classic/scheme/lists.lua)

**scimark** (5)

- train — [`fft`](cases/classic/scimark/fft.lua), [`lu`](cases/classic/scimark/lu.lua), [`montecarlo`](cases/classic/scimark/montecarlo.lua), [`sor`](cases/classic/scimark/sor.lua), [`sparse`](cases/classic/scimark/sparse.lua)

**sequences** (7)

- evaluation — [`bitonic_network`](cases/classic/sequences/primitives.lua), [`connected_components`](cases/classic/sequences/primitives.lua), [`kmp_matches`](cases/classic/sequences/primitives.lua), [`list_ranking`](cases/classic/sequences/primitives.lua), [`maximal_independent_set`](cases/classic/sequences/primitives.lua), [`merge_by_rank`](cases/classic/sequences/primitives.lua), [`prefix_scan`](cases/classic/sequences/primitives.lua)

**shootout** (9)

- train — [`binarytrees`](cases/classic/shootout/binarytrees.lua), [`fannkuch`](cases/classic/shootout/fannkuch.lua), [`fasta`](cases/classic/shootout/sequences.lua), [`knucleotide`](cases/classic/shootout/knucleotide.lua), [`mandelbrot`](cases/classic/shootout/mandelbrot.lua), [`nbody`](cases/classic/shootout/nbody.lua), [`regex_redux`](cases/classic/shootout/sequences.lua), [`revcomp`](cases/classic/shootout/sequences.lua), [`spectralnorm`](cases/classic/shootout/spectralnorm.lua)

**sunspider** (8)

- evaluation — [`3d-cube`](cases/classic/sunspider/3d-cube.lua), [`3d-morph`](cases/classic/sunspider/3d-morph.lua), [`3d-raytrace`](cases/classic/sunspider/3d-raytrace.lua), [`controlflow-recursive`](cases/classic/sunspider/controlflow-recursive.lua), [`fannkuch`](cases/classic/sunspider/fannkuch.lua), [`math-cordic`](cases/classic/sunspider/math-cordic.lua), [`math-partial-sums`](cases/classic/sunspider/math-partial-sums.lua), [`n-body-oop`](cases/classic/sunspider/n-body-oop.lua)

### graphics

**geometry** (4)

- evaluation — [`convex_hull`](cases/graphics/geometry/raster.lua), [`line_raster`](cases/graphics/geometry/raster.lua), [`mesh_normals`](cases/graphics/geometry/raster.lua), [`point_in_polygon`](cases/graphics/geometry/raster.lua)

**render** (5)

- train — [`fish_school`](cases/graphics/render/fish_school.lua), [`photo_filter`](cases/graphics/render/photo_filter.lua), [`ray_spheres`](cases/graphics/render/ray_spheres.lua), [`raytrace`](cases/graphics/render/raytrace.lua), [`widget_layout`](cases/graphics/render/widget_layout.lua)

**signal** (5)

- train — [`adpcm_codec`](cases/graphics/signal/adpcm_codec.lua), [`jpeg_blocks`](cases/graphics/signal/jpeg_blocks.lua), [`pitch_detect`](cases/graphics/signal/pitch_detect.lua), [`time_warping`](cases/graphics/signal/time_warping.lua), [`uart_decoder`](cases/graphics/signal/uart_decoder.lua)

### languages

**compilers** (5)

- evaluation — [`fennel_compile`](cases/languages/compilers/suite.lua), [`fennel_eval`](cases/languages/compilers/suite.lua), [`fennel_view`](cases/languages/compilers/suite.lua), [`teal_diagnostics`](cases/languages/compilers/suite.lua), [`teal_types`](cases/languages/compilers/suite.lua)

**evaluation** (4)

- train — [`ast_walk`](cases/languages/evaluation/expressions.lua), [`compile_closures`](cases/languages/evaluation/expressions.lua), [`source_codegen`](cases/languages/evaluation/expressions.lua), [`visitor`](cases/languages/evaluation/expressions.lua)

**grammars** (6)

- evaluation — [`ancestor_rules`](cases/languages/grammars/constraints.lua), [`nested_records`](cases/languages/grammars/constraints.lua), [`parse_forest`](cases/languages/grammars/recognition.lua), [`sequence_tagging`](cases/languages/grammars/recognition.lua), [`type_unification`](cases/languages/grammars/constraints.lua), [`word_lattice`](cases/languages/grammars/recognition.lua)

**interpreters** (3)

- train — [`scheme_closures`](cases/languages/interpreters/scheme_closures.lua), [`spreadsheet`](cases/languages/interpreters/spreadsheet.lua), [`symbolic_derivatives`](cases/languages/interpreters/symbolic_derivatives.lua)

**toolchain** (6)

- train — [`branch_relaxation`](cases/languages/toolchain/backend.lua), [`linear_scan`](cases/languages/toolchain/backend.lua), [`link_sections`](cases/languages/toolchain/backend.lua), [`live_ranges`](cases/languages/toolchain/backend.lua), [`stack_fusion`](cases/languages/toolchain/backend.lua), [`value_numbering`](cases/languages/toolchain/backend.lua)

### libraries

**argparse** (10)

- train — [`argparse_build_definitions`](cases/libraries/argparse/toolchain.lua), [`argparse_commands`](cases/libraries/argparse/suite.lua), [`argparse_completion`](cases/libraries/argparse/toolchain.lua), [`argparse_conflicts`](cases/libraries/argparse/suite.lua), [`argparse_construction`](cases/libraries/argparse/suite.lua), [`argparse_coordinate_sets`](cases/libraries/argparse/toolchain.lua), [`argparse_errors`](cases/libraries/argparse/suite.lua), [`argparse_help`](cases/libraries/argparse/suite.lua), [`argparse_nested_actions`](cases/libraries/argparse/toolchain.lua), [`argparse_options`](cases/libraries/argparse/suite.lua)

**bint** (13)

- train — [`base36`](cases/libraries/bint/suite.lua)⁵, [`binomial`](cases/libraries/bint/suite.lua)⁵, [`bit_window`](cases/libraries/bint/suite.lua)⁵, [`byte_order`](cases/libraries/bint/suite.lua)⁵, [`decimal_io`](cases/libraries/bint/suite.lua)⁵, [`division`](cases/libraries/bint/suite.lua)⁵, [`factorial`](cases/libraries/bint/suite.lua)⁵, [`fibonacci`](cases/libraries/bint/suite.lua)⁵, [`fixed_point_e`](cases/libraries/bint/suite.lua)⁵, [`pidigits`](cases/libraries/bint/suite.lua)⁵, [`powers`](cases/libraries/bint/suite.lua)⁵, [`secp256k1_bint`](cases/libraries/bint/secp256k1_bint.lua)⁵, [`signed_rounding`](cases/libraries/bint/suite.lua)⁵

**collections** (3)

- train — [`emergency_ward`](cases/libraries/collections/emergency_ward.lua), [`layout_engine`](cases/libraries/collections/layout_engine.lua), [`sales_moses`](cases/libraries/collections/sales_moses.lua)

**data** (6)

- train — [`archive_libdeflate`](cases/libraries/data/archive_libdeflate.lua), [`deployment_tinyyaml`](cases/libraries/data/deployment_tinyyaml.lua), [`orders_lunajson`](cases/libraries/data/orders_lunajson.lua), [`sales_ftcsv`](cases/libraries/data/sales_ftcsv.lua), [`savegame_binser`](cases/libraries/data/savegame_binser.lua), [`tracks_xml2lua`](cases/libraries/data/tracks_xml2lua.lua)

**documents** (12)

- train — [`etlua_compile`](cases/libraries/documents/suite.lua), [`etlua_components`](cases/libraries/documents/reports.lua), [`etlua_render`](cases/libraries/documents/suite.lua), [`markdown`](cases/libraries/documents/suite.lua), [`markdown_release_notes`](cases/libraries/documents/reports.lua), [`peg_captures`](cases/libraries/documents/suite.lua), [`peg_log_records`](cases/libraries/documents/reports.lua), [`peg_recursive`](cases/libraries/documents/suite.lua), [`slaxml_dom`](cases/libraries/documents/suite.lua), [`slaxml_embedded_text`](cases/libraries/documents/reports.lua), [`slaxml_namespace_filter`](cases/libraries/documents/reports.lua), [`slaxml_sax`](cases/libraries/documents/suite.lua)

**functional** (10)

- train — [`chain`](cases/libraries/functional/suite.lua), [`cycle`](cases/libraries/functional/suite.lua), [`filter_map`](cases/libraries/functional/suite.lua), [`paginated_stream`](cases/libraries/functional/pipelines.lua), [`partition`](cases/libraries/functional/suite.lua), [`short_circuit`](cases/libraries/functional/pipelines.lua), [`zip`](cases/libraries/functional/suite.lua)
- holdout — [`enumerate`](cases/libraries/functional/suite.lua), [`log_selection`](cases/libraries/functional/pipelines.lua), [`product_index`](cases/libraries/functional/pipelines.lua)

**game** (14)

- train — [`middleclass_inheritance`](cases/libraries/game/suite.lua)
- evaluation — [`classic_objects`](cases/libraries/game/suite.lua), [`classic_projectiles`](cases/libraries/game/simulation.lua), [`classic_subtype`](cases/libraries/game/suite.lua), [`lume_cache`](cases/libraries/game/suite.lua), [`lume_dialogue`](cases/libraries/game/suite.lua), [`lume_event_bus`](cases/libraries/game/simulation.lua), [`lume_inventory`](cases/libraries/game/suite.lua), [`lume_motion`](cases/libraries/game/suite.lua), [`lume_palette`](cases/libraries/game/simulation.lua), [`lume_save`](cases/libraries/game/suite.lua), [`middleclass_dispatch`](cases/libraries/game/suite.lua), [`middleclass_mixin`](cases/libraries/game/suite.lua), [`middleclass_rules`](cases/libraries/game/simulation.lua)

**math** (3)

- train — [`repository_sha1`](cases/libraries/math/repository_sha1.lua), [`terrain_mesh`](cases/libraries/math/terrain_mesh.lua), [`warehouse_routing`](cases/libraries/math/warehouse_routing.lua)

**messagepack** (4)

- train — [`integer_widths`](cases/libraries/messagepack/suite.lua)⁵, [`pack`](cases/libraries/messagepack/suite.lua)⁵, [`stream`](cases/libraries/messagepack/suite.lua)⁵, [`unpack`](cases/libraries/messagepack/suite.lua)⁵

**penlight** (21)

- train — [`comprehension`](cases/libraries/penlight/suite.lua), [`deepcompare`](cases/libraries/penlight/suite.lua), [`deepcopy`](cases/libraries/penlight/suite.lua), [`inventory_delta`](cases/libraries/penlight/workflows.lua), [`invoice_columns`](cases/libraries/penlight/workflows.lua), [`lazy_sequence`](cases/libraries/penlight/processing.lua), [`list_pipeline`](cases/libraries/penlight/suite.lua), [`lua_lexer`](cases/libraries/penlight/suite.lua), [`metric_stream`](cases/libraries/penlight/workflows.lua), [`multimap`](cases/libraries/penlight/processing.lua), [`ordered_map`](cases/libraries/penlight/suite.lua), [`permutations`](cases/libraries/penlight/processing.lua), [`pretty_print`](cases/libraries/penlight/suite.lua), [`set_math`](cases/libraries/penlight/suite.lua), [`settings_roundtrip`](cases/libraries/penlight/workflows.lua), [`shipment_batches`](cases/libraries/penlight/workflows.lua), [`sip_parser`](cases/libraries/penlight/processing.lua), [`slice_assign`](cases/libraries/penlight/suite.lua), [`stringx`](cases/libraries/penlight/suite.lua), [`table_count`](cases/libraries/penlight/suite.lua), [`template`](cases/libraries/penlight/processing.lua)

**serialization** (19)

- train — [`dkjson_custom_types`](cases/libraries/serialization/suite.lua), [`dkjson_decode`](cases/libraries/serialization/suite.lua), [`dkjson_encode`](cases/libraries/serialization/suite.lua), [`dkjson_event_export`](cases/libraries/serialization/interchange.lua), [`dkjson_exception_recovery`](cases/libraries/serialization/interchange.lua), [`dkjson_merge_patch`](cases/libraries/serialization/interchange.lua), [`dkjson_pretty`](cases/libraries/serialization/suite.lua), [`dkjson_rejections`](cases/libraries/serialization/suite.lua), [`dkjson_stream`](cases/libraries/serialization/suite.lua), [`dkjson_utf16`](cases/libraries/serialization/suite.lua), [`inspect_cycles`](cases/libraries/serialization/suite.lua), [`inspect_tree`](cases/libraries/serialization/suite.lua), [`inspect_truncate`](cases/libraries/serialization/interchange.lua), [`rxi_bad_documents`](cases/libraries/serialization/suite.lua), [`rxi_decode`](cases/libraries/serialization/suite.lua), [`rxi_encode`](cases/libraries/serialization/suite.lua), [`serpent_graph`](cases/libraries/serialization/suite.lua), [`serpent_line`](cases/libraries/serialization/suite.lua), [`serpent_workspace`](cases/libraries/serialization/interchange.lua)

**tools** (5)

- train — [`api_gateway`](cases/libraries/tools/api_gateway.lua), [`invoices_lustache`](cases/libraries/tools/invoices_lustache.lua), [`linter_luaparse`](cases/libraries/tools/linter_luaparse.lua), [`order_validation`](cases/libraries/tools/order_validation.lua), [`timesheet_date`](cases/libraries/tools/timesheet_date.lua)

### loops

**control** (11)

- train — [`accfield`](cases/loops/control/accfield.lua), [`bestscore`](cases/loops/control/bestscore.lua)⁵, [`byname`](cases/loops/control/byname.lua), [`callkinds`](cases/loops/control/callkinds.lua)⁵, [`fieldvar`](cases/loops/control/fieldvar.lua), [`piecewise`](cases/loops/control/piecewise.lua)ᵇ, [`regsfull`](cases/loops/control/regsfull.lua)⁵, [`twofun`](cases/loops/control/twofun.lua)⁵, [`twolevel`](cases/loops/control/twolevel.lua), [`upscale`](cases/loops/control/upscale.lua), [`weights`](cases/loops/control/weights.lua)

**globals** (7)

- train — [`config`](cases/loops/globals/config.lua), [`gcount`](cases/loops/globals/gcount.lua), [`gcount5`](cases/loops/globals/gcount5.lua)ᵇ, [`glast`](cases/loops/globals/glast.lua)⁵, [`globals`](cases/loops/globals/globals.lua), [`gtotal`](cases/loops/globals/gtotal.lua)⁵, [`recstep`](cases/loops/globals/recstep.lua)⁵

**integer** (7)

- train — [`fieldbits`](cases/loops/integer/fieldbits.lua)ᵇ, [`flags`](cases/loops/integer/flags.lua)ᵇ, [`floatbits`](cases/loops/integer/floatbits.lua)ᵇ, [`halfbits`](cases/loops/integer/halfbits.lua)⁵, [`popcount`](cases/loops/integer/popcount.lua)⁵, [`stack`](cases/loops/integer/stack.lua)⁵, [`xorshift`](cases/loops/integer/xorshift.lua)⁵

**math** (6)

- train — [`babs`](cases/loops/math/babs.lua), [`bfloor`](cases/loops/math/bfloor.lua), [`bminint`](cases/loops/math/bminint.lua)ᵇ, [`bminmax`](cases/loops/math/bminmax.lua), [`horner`](cases/loops/math/horner.lua), [`trig`](cases/loops/math/trig.lua)

**memory** (13)

- train — [`bytesum`](cases/loops/memory/bytesum.lua), [`emptylen`](cases/loops/memory/emptylen.lua), [`gridrows`](cases/loops/memory/gridrows.lua)⁵, [`hist`](cases/loops/memory/hist.lua), [`lenbound`](cases/loops/memory/lenbound.lua), [`link`](cases/loops/memory/link.lua), [`minmem`](cases/loops/memory/minmem.lua), [`nest5`](cases/loops/memory/nest5.lua)ᵇ, [`nested`](cases/loops/memory/nested.lua), [`points`](cases/loops/memory/points.lua), [`records`](cases/loops/memory/records.lua), [`ring`](cases/loops/memory/ring.lua), [`seen`](cases/loops/memory/seen.lua)

**types** (15)

- train — [`altcall`](cases/loops/types/altcall.lua)⁵, [`altcallee`](cases/loops/types/altcallee.lua), [`eithersum`](cases/loops/types/eithersum.lua), [`fewafter`](cases/loops/types/fewafter.lua)⁵, [`fieldsafter`](cases/loops/types/fieldsafter.lua)⁵, [`matmix`](cases/loops/types/matmix.lua), [`midfloat`](cases/loops/types/midfloat.lua), [`mixedarr`](cases/loops/types/mixedarr.lua)⁵, [`mixedflags`](cases/loops/types/mixedflags.lua)ᵇ, [`mixedsum`](cases/loops/types/mixedsum.lua), [`oneafter`](cases/loops/types/oneafter.lua)⁵, [`onemixed`](cases/loops/types/onemixed.lua)⁵, [`phases`](cases/loops/types/phases.lua), [`zerofields`](cases/loops/types/zerofields.lua), [`zeroinit`](cases/loops/types/zeroinit.lua)⁵

### lua55

**collector** (5)

- evaluation — [`ephemerons`](cases/lua55/collector/gc.lua)⁵, [`finalizer_resurrection`](cases/lua55/collector/gc.lua)⁵, [`generational`](cases/lua55/collector/gc.lua)⁵, [`incremental`](cases/lua55/collector/gc.lua)⁵, [`step_budget`](cases/lua55/collector/steps.lua)

**encoding** (11)

- holdout — [`alignment`](cases/lua55/encoding/suite.lua)⁵, [`build`](cases/lua55/encoding/suite.lua)⁵, [`charpattern`](cases/lua55/encoding/suite.lua)⁵, [`codepoints`](cases/lua55/encoding/suite.lua)⁵, [`invalid`](cases/lua55/encoding/suite.lua)⁵, [`offset`](cases/lua55/encoding/suite.lua)⁵, [`pack_big_endian`](cases/lua55/encoding/suite.lua)⁵, [`roundtrip_floats`](cases/lua55/encoding/suite.lua)⁵, [`strings`](cases/lua55/encoding/suite.lua)⁵, [`unpack_records`](cases/lua55/encoding/suite.lua)⁵, [`validate`](cases/lua55/encoding/suite.lua)⁵

**exactness** (10)

- evaluation — [`decimal_limits`](cases/lua55/exactness/boundaries.lua)⁵, [`division_overflow`](cases/lua55/exactness/boundaries.lua)⁵, [`extreme_trip_count`](cases/lua55/exactness/boundaries.lua)⁵, [`for_limit_coercion`](cases/lua55/exactness/boundaries.lua)⁵, [`integer_key_alias`](cases/lua55/exactness/boundaries.lua)⁵, [`mixed_comparison`](cases/lua55/exactness/boundaries.lua)⁵, [`mixed_remainder`](cases/lua55/exactness/boundaries.lua)⁵, [`shift_width`](cases/lua55/exactness/boundaries.lua)⁵, [`signed_zero`](cases/lua55/exactness/boundaries.lua)⁵, [`unordered_values`](cases/lua55/exactness/boundaries.lua)⁵

**integers** (14)

- train — [`bit_queens`](cases/lua55/integers/suite.lua)⁵, [`bit_scan`](cases/lua55/integers/suite.lua)⁵, [`bitset_sieve`](cases/lua55/integers/suite.lua)⁵, [`convert_exact`](cases/lua55/integers/suite.lua)⁵, [`floor_division`](cases/lua55/integers/suite.lua)⁵, [`morton`](cases/lua55/integers/suite.lua)⁵, [`packed_color`](cases/lua55/integers/suite.lua)⁵, [`random_range`](cases/lua55/integers/suite.lua)⁵, [`rotate`](cases/lua55/integers/suite.lua)⁵, [`signed_boundary`](cases/lua55/integers/suite.lua)⁵, [`to_hex`](cases/lua55/integers/suite.lua)⁵, [`unsigned_min`](cases/lua55/integers/suite.lua)⁵, [`wide_keys`](cases/lua55/integers/suite.lua)⁵, [`wide_multiply`](cases/lua55/integers/suite.lua)⁵

**language** (15)

- train — [`close_coroutine`](cases/lua55/language/suite.lua)⁵, [`close_error`](cases/lua55/language/suite.lua)⁵, [`close_order`](cases/lua55/language/suite.lua)⁵, [`const_binding`](cases/lua55/language/suite.lua)⁵, [`custom_pairs`](cases/lua55/language/suite.lua)⁵, [`declared_global`](cases/lua55/language/suite.lua)⁵, [`environment`](cases/lua55/language/suite.lua)⁵, [`escape_varargs`](cases/lua55/language/suite.lua)⁵, [`gc_finalizers`](cases/lua55/language/suite.lua)⁵, [`integer_metamethods`](cases/lua55/language/suite.lua)⁵, [`iterator_close`](cases/lua55/language/suite.lua)⁵, [`len_metamethod`](cases/lua55/language/suite.lua)⁵, [`mutate_varargs`](cases/lua55/language/suite.lua)⁵, [`named_varargs`](cases/lua55/language/suite.lua)⁵, [`table_create`](cases/lua55/language/suite.lua)⁵

**unwinding** (10)

- train — [`cancellation_error`](cases/lua55/unwinding/scopes.lua)⁵, [`close_captured_local`](cases/lua55/unwinding/scopes.lua)⁵, [`close_vararg`](cases/lua55/unwinding/scopes.lua)⁵, [`close_yield`](cases/lua55/unwinding/scopes.lua)⁵, [`goto_cleanup`](cases/lua55/unwinding/scopes.lua)⁵, [`iterator_failure`](cases/lua55/unwinding/scopes.lua)⁵, [`nested_rollback`](cases/lua55/unwinding/scopes.lua)⁵, [`optional_guard`](cases/lua55/unwinding/scopes.lua)⁵, [`replaced_exception`](cases/lua55/unwinding/scopes.lua)⁵, [`return_snapshot`](cases/lua55/unwinding/scopes.lua)⁵

### numeric

**analysis** (10)

- train — [`bezier`](cases/numeric/analysis/solvers.lua), [`bisection`](cases/numeric/analysis/solvers.lua), [`cholesky`](cases/numeric/analysis/solvers.lua), [`heat_equation`](cases/numeric/analysis/solvers.lua), [`horner_derivative`](cases/numeric/analysis/solvers.lua), [`logistic`](cases/numeric/analysis/solvers.lua), [`newton`](cases/numeric/analysis/solvers.lua), [`rk4`](cases/numeric/analysis/solvers.lua), [`simpson`](cases/numeric/analysis/solvers.lua), [`tridiagonal`](cases/numeric/analysis/solvers.lua)

**discrete** (8)

- train — [`bigint`](cases/numeric/discrete/bigint.lua), [`calendar`](cases/numeric/discrete/calendar.lua), [`elliptic_curve`](cases/numeric/discrete/elliptic_curve.lua), [`frame_checksums`](cases/numeric/discrete/frame_checksums.lua), [`lehmer_codes`](cases/numeric/discrete/lehmer_codes.lua), [`pollard_rho`](cases/numeric/discrete/pollard_rho.lua), [`sha256`](cases/numeric/discrete/sha256.lua), [`sieve`](cases/numeric/discrete/sieve.lua)

**linear** (5)

- train — [`array3d`](cases/numeric/linear/array3d.lua), [`jacobi_eigen`](cases/numeric/linear/jacobi_eigen.lua), [`matmul`](cases/numeric/linear/matmul.lua), [`matrixlib`](cases/numeric/linear/matrixlib.lua), [`simplex_lp`](cases/numeric/linear/simplex_lp.lua)

**models** (6)

- train — [`adaptive_quadrature`](cases/numeric/models/adaptive_quadrature.lua), [`customer_segments`](cases/numeric/models/customer_segments.lua), [`motor_tuning`](cases/numeric/models/motor_tuning.lua), [`peak_fit`](cases/numeric/models/peak_fit.lua), [`sandpile`](cases/numeric/models/sandpile.lua), [`sensor_stats`](cases/numeric/models/sensor_stats.lua)

**statistics** (7)

- evaluation — [`autocorrelation`](cases/numeric/statistics/estimators.lua), [`kahan`](cases/numeric/statistics/estimators.lua), [`kmeans_1d`](cases/numeric/statistics/estimators.lua), [`moving_average`](cases/numeric/statistics/estimators.lua), [`regression`](cases/numeric/statistics/estimators.lua), [`reservoir`](cases/numeric/statistics/estimators.lua), [`welford`](cases/numeric/statistics/estimators.lua)

### runtime

**aliases** (9)

- train — [`index_before_write`](cases/runtime/aliases/stores.lua), [`index_overlap`](cases/runtime/aliases/stores.lua), [`indirect_cycle`](cases/runtime/aliases/stores.lua), [`overlapping_stores`](cases/runtime/aliases/stores.lua), [`rebound_root`](cases/runtime/aliases/stores.lua), [`rotate_references`](cases/runtime/aliases/stores.lua), [`shared_upvalue_slot`](cases/runtime/aliases/stores.lua), [`store_from_callback`](cases/runtime/aliases/stores.lua), [`transient_record`](cases/runtime/aliases/stores.lua)

**calls** (17)

- train — [`adjust_results`](cases/runtime/calls/suite.lua), [`church`](cases/runtime/calls/suite.lua), [`closed_loop_variables`](cases/runtime/calls/suite.lua), [`continuation`](cases/runtime/calls/suite.lua), [`direct`](cases/runtime/calls/suite.lua), [`fixpoint`](cases/runtime/calls/suite.lua), [`indirect`](cases/runtime/calls/suite.lua), [`multiple_results`](cases/runtime/calls/suite.lua), [`mutual`](cases/runtime/calls/suite.lua), [`nested_handler`](cases/runtime/calls/suite.lua), [`partial`](cases/runtime/calls/suite.lua), [`protected_error`](cases/runtime/calls/suite.lua), [`protected_success`](cases/runtime/calls/suite.lua), [`select_fold`](cases/runtime/calls/suite.lua), [`shared_upvalue`](cases/runtime/calls/suite.lua), [`tail`](cases/runtime/calls/suite.lua), [`unpack_range`](cases/runtime/calls/suite.lua)

**control** (4)

- train — [`coroutines`](cases/runtime/control/coroutines.lua), [`fib`](cases/runtime/control/fib.lua), [`funcs`](cases/runtime/control/funcs.lua), [`minivm`](cases/runtime/control/minivm.lua)

**dispatch** (15)

- train — [`callable`](cases/runtime/dispatch/suite.lua), [`comparator`](cases/runtime/dispatch/suite.lua), [`concat`](cases/runtime/dispatch/suite.lua), [`deep_parent`](cases/runtime/dispatch/suite.lua), [`equality`](cases/runtime/dispatch/suite.lua), [`lazy_fields`](cases/runtime/dispatch/suite.lua), [`metatable_swap`](cases/runtime/dispatch/suite.lua), [`polymorphic_methods`](cases/runtime/dispatch/suite.lua), [`prototype`](cases/runtime/dispatch/suite.lua), [`proxy`](cases/runtime/dispatch/suite.lua), [`read_only`](cases/runtime/dispatch/suite.lua), [`replace_method`](cases/runtime/dispatch/suite.lua), [`reverse_operator`](cases/runtime/dispatch/suite.lua), [`tostring`](cases/runtime/dispatch/suite.lua), [`vector_add`](cases/runtime/dispatch/suite.lua)

**fibers** (8)

- evaluation — [`bidirectional`](cases/runtime/fibers/suite.lua), [`errors`](cases/runtime/fibers/suite.lua), [`iterator`](cases/runtime/fibers/suite.lua), [`pipeline`](cases/runtime/fibers/suite.lua), [`protected_yield`](cases/runtime/fibers/suite.lua), [`ring`](cases/runtime/fibers/suite.lua), [`spawn`](cases/runtime/fibers/suite.lua), [`tree_walk`](cases/runtime/fibers/suite.lua)

**frames** (9)

- train — [`callback_unwind`](cases/runtime/frames/stack.lua), [`error_closure`](cases/runtime/frames/stack.lua), [`open_capture`](cases/runtime/frames/stack.lua), [`reentrant_handler`](cases/runtime/frames/stack.lua), [`register_pressure`](cases/runtime/frames/stack.lua), [`suspended_recursion`](cases/runtime/frames/stack.lua), [`tail_fanout`](cases/runtime/frames/stack.lua), [`unpack_overlap`](cases/runtime/frames/stack.lua), [`vararg_constructor`](cases/runtime/frames/stack.lua)

**hotpaths** (9)

- train — [`bidirectional_stride`](cases/runtime/hotpaths/loops.lua), [`branch_phases`](cases/runtime/hotpaths/loops.lua), [`captured_comparator`](cases/runtime/hotpaths/loops.lua), [`nested_search`](cases/runtime/hotpaths/loops.lua), [`pattern_callback`](cases/runtime/hotpaths/loops.lua), [`prefix_moments`](cases/runtime/hotpaths/loops.lua), [`repeated_restart`](cases/runtime/hotpaths/loops.lua), [`row_copy`](cases/runtime/hotpaths/loops.lua), [`shrinking_bound`](cases/runtime/hotpaths/loops.lua)

**inlinecache** (9)

- train — [`builtin_identity`](cases/runtime/inlinecache/sites.lua), [`negative_lookup`](cases/runtime/inlinecache/sites.lua), [`write_through`](cases/runtime/inlinecache/sites.lua)
- holdout — [`callee_environment`](cases/runtime/inlinecache/sites.lua), [`index_kind`](cases/runtime/inlinecache/sites.lua), [`library_shadow`](cases/runtime/inlinecache/sites.lua), [`operator_precedence`](cases/runtime/inlinecache/sites.lua), [`prototype_reparent`](cases/runtime/inlinecache/sites.lua), [`shape_fanout`](cases/runtime/inlinecache/sites.lua)

**iteration** (8)

- train — [`chunked`](cases/runtime/iteration/iterators.lua), [`ipairs`](cases/runtime/iteration/iterators.lua), [`next`](cases/runtime/iteration/iterators.lua), [`pairs`](cases/runtime/iteration/iterators.lua), [`sparse_filter`](cases/runtime/iteration/iterators.lua), [`stateful`](cases/runtime/iteration/iterators.lua), [`stateless`](cases/runtime/iteration/iterators.lua), [`zip`](cases/runtime/iteration/iterators.lua)

**lifetimes** (7)

- evaluation — [`bursty_survivors`](cases/runtime/lifetimes/graphs.lua), [`cache_leases`](cases/runtime/lifetimes/graphs.lua), [`detached_ring`](cases/runtime/lifetimes/graphs.lua), [`history_sharing`](cases/runtime/lifetimes/graphs.lua), [`revoked_closures`](cases/runtime/lifetimes/graphs.lua), [`shared_dag`](cases/runtime/lifetimes/graphs.lua), [`suspended_roots`](cases/runtime/lifetimes/graphs.lua)

**memory** (9)

- train — [`boehm`](cases/runtime/memory/suite.lua), [`cycles`](cases/runtime/memory/suite.lua), [`long_strings`](cases/runtime/memory/suite.lua), [`old_to_young`](cases/runtime/memory/suite.lua), [`pool`](cases/runtime/memory/suite.lua), [`pruning`](cases/runtime/memory/suite.lua), [`short_strings`](cases/runtime/memory/suite.lua), [`weak_keys`](cases/runtime/memory/suite.lua), [`weak_values`](cases/runtime/memory/suite.lua)

**transitions** (11)

- train — [`callee_mutation`](cases/runtime/transitions/guards.lua), [`late_metamethod`](cases/runtime/transitions/guards.lua), [`monomorphic_to_mixed`](cases/runtime/transitions/guards.lua)
- holdout — [`changes_after_yield`](cases/runtime/transitions/guards.lua), [`closure_retention`](cases/runtime/transitions/guards.lua), [`integer_to_fraction`](cases/runtime/transitions/guards.lua), [`key_migration`](cases/runtime/transitions/guards.lua), [`rare_errors`](cases/runtime/transitions/guards.lua), [`rare_exit`](cases/runtime/transitions/guards.lua), [`return_arity`](cases/runtime/transitions/guards.lua), [`table_to_metatable`](cases/runtime/transitions/guards.lua)

### stdlib

**loading** (7)

- evaluation — [`compile_source`](cases/stdlib/loading/chunks.lua), [`dump_binary`](cases/stdlib/loading/chunks.lua), [`load_binary`](cases/stdlib/loading/chunks.lua), [`reader`](cases/stdlib/loading/chunks.lua), [`reload`](cases/stdlib/loading/chunks.lua), [`require_cached`](cases/stdlib/loading/chunks.lua), [`syntax_errors`](cases/stdlib/loading/chunks.lua)

**math** (10)

- train — [`clamp`](cases/stdlib/math/functions.lua), [`fmod`](cases/stdlib/math/functions.lua), [`hyperbolic`](cases/stdlib/math/functions.lua), [`hypotenuse`](cases/stdlib/math/functions.lua), [`inverse`](cases/stdlib/math/functions.lua), [`log_bins`](cases/stdlib/math/functions.lua), [`polar`](cases/stdlib/math/functions.lua), [`powers`](cases/stdlib/math/functions.lua), [`split_fraction`](cases/stdlib/math/functions.lua), [`trig`](cases/stdlib/math/functions.lua)

**patterns** (14)

- train — [`anchored`](cases/stdlib/patterns/matching.lua), [`backreference`](cases/stdlib/patterns/matching.lua), [`balanced`](cases/stdlib/patterns/matching.lua), [`bounded_backtrack`](cases/stdlib/patterns/matching.lua), [`captures`](cases/stdlib/patterns/matching.lua), [`escape_url`](cases/stdlib/patterns/matching.lua), [`frontier`](cases/stdlib/patterns/matching.lua), [`function_replace`](cases/stdlib/patterns/matching.lua), [`literal_replace`](cases/stdlib/patterns/matching.lua), [`lookup_replace`](cases/stdlib/patterns/matching.lua), [`nongreedy`](cases/stdlib/patterns/matching.lua), [`plain_find`](cases/stdlib/patterns/matching.lua), [`positions`](cases/stdlib/patterns/matching.lua), [`quoted_strings`](cases/stdlib/patterns/matching.lua)

**strings** (14)

- train — [`append`](cases/stdlib/strings/creation.lua), [`byte_scan`](cases/stdlib/strings/creation.lua), [`byte_tuple`](cases/stdlib/strings/creation.lua), [`case_fold`](cases/stdlib/strings/creation.lua), [`char_tuple`](cases/stdlib/strings/creation.lua), [`format_float`](cases/stdlib/strings/creation.lua), [`format_integer`](cases/stdlib/strings/creation.lua), [`join`](cases/stdlib/strings/creation.lua), [`long_slice`](cases/stdlib/strings/creation.lua), [`numeric_parse`](cases/stdlib/strings/creation.lua), [`radix_parse`](cases/stdlib/strings/creation.lua), [`reverse`](cases/stdlib/strings/creation.lua), [`slice`](cases/stdlib/strings/creation.lua), [`suffix_compare`](cases/stdlib/strings/creation.lua)

**tables** (16)

- train — [`delete_reinsert`](cases/stdlib/tables/access.lua), [`dense_read`](cases/stdlib/tables/access.lua), [`fractional`](cases/stdlib/tables/access.lua), [`front_queue`](cases/stdlib/tables/access.lua), [`functions_as_keys`](cases/stdlib/tables/access.lua), [`identity`](cases/stdlib/tables/access.lua), [`index_zero`](cases/stdlib/tables/access.lua), [`matrix_transpose`](cases/stdlib/tables/access.lua), [`middle_splice`](cases/stdlib/tables/access.lua), [`mixed_constructor`](cases/stdlib/tables/access.lua), [`negative_cache`](cases/stdlib/tables/access.lua), [`raw_ops`](cases/stdlib/tables/access.lua), [`reverse_fill`](cases/stdlib/tables/access.lua), [`sparse_numbers`](cases/stdlib/tables/access.lua), [`strided`](cases/stdlib/tables/access.lua), [`string_hits`](cases/stdlib/tables/access.lua)
