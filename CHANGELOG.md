# CausalStructures changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.6.0] - 2026-12-28

### New features

- `iv_set`: new `include` keyword forces nodes into the instrument, matching `all_iv_sets`. (#27)
- Graph constructors accept a bare `Symbol` as an isolated node, e.g. `DAG(directed(:A, :B), :C)`; `node(:C)` still works. (#29)
- `markov_equivalent` compares any two graphs from the same separation family: a `DAG` or `AbstractPDAG` (`PDAG`, `CPDAG`, `MPDAG`) with another, or an `AbstractAG` (`AG`, `MAG`) or `PAG` with another, e.g. `markov_equivalent(dag, cpdag)` or `markov_equivalent(mag, pag)`. (#31)
- `backdoor_set` on a `DAG` or `ADMG` accepts node sets for `x` and `y`, like `is_valid_backdoor` and `all_backdoor_sets`. (#32)
- `ancestors`, `descendants`, `anteriors`, `posteriors`, `possible_ancestors` and `possible_descendants` accept a vector of nodes, returning the union over its members. With `open = true` every member is excluded, even one reached from another member. (#33)
- `adjustment_set`: new `type = :minimal` on `DAG` and `AbstractPDAG` returns a minimal adjustment set, one with no valid proper subset. It accepts `include` and `restrict`, which until now only `type = :backdoor` on a `DAG` supported. (#34)
- `confusion` and `confusion_metrics` give the confusion matrix and rates (precision, recall, F1, …) of an estimated graph against a true graph, for adjacencies or, with `type = :arrowhead`, arrowheads. (#36)
- `skeleton_fit_test`: exact test of whether an estimated skeleton beats random guessing (Petersen 2025). (#36)

### Bug fixes

- `DAG(node(:A), [directed(:B, :C)])` (one isolated node followed by an edge vector) threw a `MethodError`, as did the same call for every graph class. (#29)
- `aid` with `type = :ancestor` no longer puts the treatment in its own adjustment set when the `"open"` preference is set to `false`. (#26)
- Edges `A <-o B` and `A --o B` printed as `A Arrow - Circle B` and `A Tail - Circle B`, which could not be parsed back. They now print in the edge DSL.
- Printing an edge or graph compiles under `juliac --trim=safe` on Julia 1.13.

## [1.5.0] - 2026-12-07

### New features

- `plot`: a style `Dict` key can be a vector (or set) to style several nodes or edges at once, e.g. `node_color = Dict([:X, :Y] => :gold)` or `edge_color = Dict([(:A, :X), (:X, :Y)] => :red)`. A node's or edge's own key outranks a group containing it.
- `id` and `idc`: new `prune` keyword removes variables the effect does not need (Tikka & Karvanen 2018), often giving a shorter formula.
- `latent_project` now accepts an `ADMG`.

### Other changes

- `plot`: nodes, labels, edges, and arrowheads are now drawn in screen (pixel) space. Nodes keep their size when you zoom, and stay round even when the `Axis` has different x and y scales, so `plot!` no longer needs `aspect = DataAspect()`. To keep the layout's proportions, give the `Axis` `autolimitaspect = 1`, as `plot` now does. `stretch_to_fig_size = true` now stretches only the node positions, not the nodes themselves.
- `plot`: changing an attribute after plotting updates the drawn nodes and edges in place, and reruns only the steps that depend on it. A style change no longer reruns the layout algorithm, and a zoom or resize only recomputes the on-screen geometry.

### Bug fixes

- `plot`: an open-circle (`o`) endpoint no longer overlaps a `:square` or `:rect` node when its edge meets the node's side at a slant or ends near a corner, and the edge's line now starts at the circle rather than showing between it and the node.
- `plot`: a dashed `edge_linestyle` has its dashes stretched or squeezed slightly per edge so the line starts and ends on a whole dash, rather than ending on a gap or a dash cut short at an arrowhead or circle.
- `plot`: arrowheads and open-circle (`o`) endpoints no longer grow with long node labels.
- `plot`: nodes sized to fit their labels now fit them exactly, rather than to within a few percent, because their size no longer depends on an estimate of the final `Axis` limits.

### Documentation

- The documentation has been substantially rewritten to be easier to follow, especially for readers new to causal inference.

## [1.4.0] - 2026-11-27

### New features

- `has_consistent_extension(cg::AbstractPDAG)` checks whether a PDAG or MPDAG represents at least one DAG, i.e. whether `dag_from_pdag` succeeds on it. It is always `true` for a CPDAG.

### Bug fixes

- `plot`: a thick `node_strokewidth` no longer covers edge ends and arrowheads, eats into the space for the node's label, or gets cut off at the edge of the plot. The border is now drawn outside the node, so `node_radius` (or the label-fitted size) is the space inside the border, and a thicker border makes the node bigger.

### Performance

- `all_backdoor_sets` and `all_adjustment_sets` no longer build a list of every candidate set before checking them when Julia runs with several threads. Each thread now generates its share of candidates as it goes, which uses far less memory and is faster.
- `all_iv_sets` with `minimal = false` no longer builds a list of every candidate set either, which uses less memory and is somewhat faster on large inputs.

## [1.3.0] - 2026-11-17

### New features

- `add_edges`, `remove_edges`, `add_nodes` and `remove_nodes` also take the edges or nodes as one vector.

## [1.2.0] - 2026-11-09

Most of the bug fixes in this release were found while formalizing the package in Lean, following the approach of [Formalizing Julia in Lean](https://discourse.julialang.org/t/formalizing-julia-in-lean-and-finding-400-bugs-in-base/140243).

### New features

- `skeleton` now works on every graph class. Parallel edges between two nodes become one edge, and self-loops are dropped.

### Bug fixes

- `d_separated` and `m_separated` ignored nodes of `x` in `z` but not nodes of `y` in `z`, so swapping `x` and `y` could change the answer.
- Fixed `juliac --trim=safe` compile failures in `simulate_data`, graph constructors, `remove_nodes` and `BackgroundKnowledge`.
- `minimal_separator` on a `DAG` returned a set when `x` and `y` share a node.
- The adjustment, backdoor, frontdoor and IV functions now throw an `ArgumentError` for an empty `x` or `y`, instead of answering vacuously.
- The adjustment, backdoor, frontdoor and IV functions and `pagcauses` now throw an `ArgumentError` when `x` and `y` share a node. Some of them found a valid set in this case (e.g. `is_valid_adjustment(MAG("A --> B --> C"), :A, :A)` was `true`).
- `all_iv_sets` with `minimal = true` ignored `max_size` and could return larger sets.
- `is_valid_frontdoor` skipped its third condition for a node repeated in `z`, so `[:M, :M]` could be accepted when `:M` is not.
- `frontdoor_set` and `all_frontdoor_sets` broke `include ⊆ Z ⊆ restrict` when `include` was outside the candidate pool: `frontdoor_set` dropped those nodes and `all_frontdoor_sets` returned them without checking them. They now return `nothing` and no sets.
- `possible_d_sep` missed undirected neighbors of `x`.
- `neighbors` listed a node twice when an `ADMG` joins it to `node` by both `-->` and `<->`.
- `is_cpdag` and the `CPDAG` constructor accepted some undirected components that are not chordal, such as `A` joined to the chordless cycle `B --- D --- C --- E --- B`. The perfect elimination ordering test now checks the nearest later neighbour of each node instead of the farthest.
- `is_mpdag`, `is_cpdag` and the `MPDAG` and `CPDAG` constructors applied Meek's rule R4 without requiring `a` to be adjacent to `d`, so they rejected some graphs that `meek_closure` returns unchanged. R4 now matches `meek_closure` and Meek (1995).
- `meek_closure` skipped an orientation implied by one of Meek's rules when it would close a directed cycle, so it returned a graph that was not closed under Meek's rules and so not an `MPDAG`. Such a PDAG has no consistent DAG extension, and `meek_closure` now throws an `ArgumentError`. `apply_background_knowledge` and the adjustment functions on a `PDAG`, which close the graph first, throw in the same case.
- `is_mpdag`, `is_cpdag` and the `MPDAG` and `CPDAG` constructors skipped R1 when its orientation would close a directed cycle, so they accepted some graphs that are not closed under Meek's rules. Now `is_mpdag(cg)` is `true` exactly when `meek_closure(cg)` returns `cg` unchanged.
- `count_dags` and `enumerate_dags` could report DAGs with new v-structures, or throw an unrelated error, for a PDAG or MPDAG with no consistent DAG extension. They now return `0` and an empty vector.
- `shd` kept only the last edge of a node pair with two edges, such as `A --> B` and `A <-> B` in an `ADMG`, so the result depended on edge order and could be non-zero for equal graphs. It now compares all edges of the pair, and the pair still counts once.
- `hd` and `shd` counted a self-loop as a node pair, so `normalized = true` could exceed `1`. Self-loops are now ignored.
- `subgraph` silently added nodes that are not in the graph as isolated nodes. It now throws an `ArgumentError`.
- `is_simple` returned `true` for an `ADMG` with a directed and a bidirected edge between the same pair of nodes. It now returns `false`, as it does for an `UNKNOWN` with the same edges.
- `is_acyclic` missed a directed cycle in an `UNKNOWN` whose edges were built with `CausalEdge` and marks `(Arrow, Tail)`.
- `exogenous_nodes` on a `UG` returned only the isolated nodes, unlike a `PDAG` or `AG` with the same edges. It now returns every node by default. Pass the new `undirected_as_parents = true` keyword to get the isolated nodes.

## [1.1.1] - 2026-10-19

### Bug fixes

- Rules R4, R9 and R10 used by `mag_to_pag` and `PAG` were implemented wrong.
- `idp` and `cidp` could treat an edge as visible when it is visible in only some MAGs of the PAG's equivalence class, and so report an effect as identifiable when it is not.

## [1.1.0] - 2026-10-06

### New features

- `plot` gained `edge_gap`, which leaves extra space (in pixels) between each end of an edge and the node border. It accepts a scalar or a per-edge `Dict`, like the other edge styling keywords.
- `plot`'s `arrow_size` and `circle_size` now also accept a per-edge `Dict`, like the other edge styling keywords.
- `plot`'s `node_radius` and `node_padding` now also accept a per-node `Dict`, like the other node styling keywords. Nodes without a `node_radius` keep fitting their label.
- `is_valid_iv` and `all_iv_sets` take an optional conditioning set `w` for conditional instruments.
- Add `iv_set`, which finds an instrument together with the conditioning set that makes it valid.
- `all_adjustment_sets`, `all_backdoor_sets`, `all_iv_sets`, `adjustment_set` (`ADMG`, `AbstractAG`, `PAG`, and `DAG` with `type = :backdoor`) and `backdoor_set` (`DAG`, `ADMG`) take `include` and `restrict` keywords, like `minimal_separator` and `frontdoor_set`.

### Bug fixes

- `mag_to_pag` and `PAG` validation applied rule R8 with the wrong premise, so `mag_to_pag` could return non-invariant tails.

- `plot` with `stretch_to_fig_size = true` now stretches user-supplied `edge_paths` along with the node positions, so they stay attached to their nodes.

- Per-node and per-edge style `Dict`s without a `:default` key now fall back to the attribute's themed default instead of the built-in default.

- A user `edge_paths` tuple key now overrides an automatically routed path (e.g. from `layout = :sugiyama`) for the same node pair in either order.

- `plot` now throws an `ArgumentError` for non-positive `node_radius`, negative `node_padding`, `node_strokewidth`, `linewidth`, `arrow_size`, or `circle_size`, or an `edge_label_shift` outside `[0, 1]`, as it already did for `edge_gap`.

## [1.0.0] - 2026-09-28

### Breaking changes

- Invalid-argument errors now throw `ArgumentError` instead of `ErrorException`. This affects graph constructors and various functions that validate node sets, graph parameters, background knowledge, or modes. Code catching `ErrorException` from these calls should catch `ArgumentError` instead.
- `Estimand` is now a single concrete type tagged by a `kind` field (`:prob`, `:marginal`, `:product`, or `:quotient`), rather than an abstract type with the separate `Prob`, `Marginal`, `Product`, and `Quotient` subtypes, which are no longer exported. This closes the type so `id`, `idc`, `idp`, and `cidp` compile under `--trim=safe`.

### New features

Implements several metrics for comparing two graphs:

- Add `hd` (hamming distance) and `shd` (structural hamming distance) for comparing two graphs.
- Add `separation_distance` for comparing two graphs by their implied separations, with a `symmetric` keyword for the mean of both directions.
- Add `sc_metric` (alongside the one-sided variants `markov_metric` and `faithfulness_metric`) for comparing two graphs by every separation/connection statement, graded by conditioning-set order.
- Add `aid` (Adjustment Identification Distance) that compares implied causal effect estimands.

`simulate_data` gained two keywords:

- `random_sign`: draws each edge coefficient's magnitude from `coef_range` and its sign independently at random, instead of drawing the signed coefficient directly from `coef_range`.
- `error_sd` now also accepts a `(lo, hi)` tuple, drawing each node's noise standard deviation independently and uniformly from that range.

## [0.7.1] - 2026-09-24

### New features

- Implemented `markov_blanket` for a `PAG`.
- `enumerate_mags` has a `selection_bias` keyword; `selection_bias = false` returns only the MAGs without undirected edges, pruning those candidates from the search.
- `adjustment_set(::DAG)` and `adjustment_set(::AbstractPDAG)` with `type = :optimal` now warn when some node of `y` is not a (possible) descendant of `x`, since the O-set is not defined there.
- Estimands returned by `id`/`idc`/`idp`/`cidp` are simplified further.

### Bug fixes

- `markov_blanket` on an `AbstractAG` or `ADMG` missed nodes reachable through collider paths (e.g. `C` in `A <-> B <-> C`), so it could return a set too small to separate `node` from the rest of the graph.
- `meek_closure`'s R4 was missing the precondition that `a` must be adjacent to `d`, so it could orient `a --> b` in cases not actually implied by the pattern.
- The adjustment functions (`is_valid_adjustment`, `all_adjustment_sets`, `adjustment_set`) could reject valid adjustment sets and return a non-optimal set in several cases:
  - On an `AbstractPDAG` or `PAG`, nodes were treated as lying on a causal path from `x` to `y` when they do not (e.g. `B` in `B --- X --> Y`).
  - On an `MPDAG`, the separation step moralized the proper backdoor graph, which is only correct for CPDAGs. `is_valid_adjustment` and `all_adjustment_sets` now check amenability explicitly and block definite-status paths directly.
  - With several treatments on a `DAG`, `ADMG`, `AG` or `MAG`, a node was treated as causal when it reaches `y` only through another treatment (e.g. `W` in `X1 --> W --> X2 --> Y` with `x = [:X1, :X2]`). This affected `is_valid_adjustment`, `all_adjustment_sets`, and `adjustment_set(::DAG; type = :optimal)`.
- `backdoor_set` on a `CPDAG` could return an invalid set (e.g. `[]` for `X`, `Y` in `X --- A --> Y, X --> Y`).
- `is_valid_iv`/`all_iv_sets` accepted a confounded descendant of `x` as an instrument (e.g. `Z` in `X --> Z, X --> Y, U --> X + Y`).
- `possible_joint_parent_sets` could return joint parent sets that no DAG in the class realizes.
- `apply_background_knowledge` accepted background knowledge inconsistent with the graph (e.g. `A --> B, C --> B` on `A --- B --- C`) and returned a graph with a new v-structure. It now errors in those cases.

### Performance improvements

- Improved performance of `dag_from_pdag` by using the potential-sink worklist algorithm from Wienöbst, Bannach & Liśkiewicz (UAI 2021), instead of rescanning every remaining node after each removal.

## [0.7.0] - 2026-09-19

### Breaking changes

- `plot`'s visual defaults (colors, linewidths, etc) are no
  longer configurable via `Preferences.jl`. Instead, set a project-wide default with a Makie theme,
  e.g. `Makie.set_theme!(CausalGraphPlot = (node_color = :lightblue,))`.

- A per-edge style `Dict` (e.g. `edge_color`) no longer treats a bare node
  name as "every edge touching this node"; it now only matches a `CausalEdge`,
  a `(src, dst)` tuple, an edge-type symbol, or `:default`.

- `plot`'s node-label keywords `labels`, `label_color`, `label_fontsize`, and `label_font`
  are renamed to `node_labels`, `node_label_color`, `node_label_fontsize`, and
  `node_label_font`, for consistency with the `node_*`/`edge_*` naming used elsewhere.

- `condition_marginalize`'s keywords `cond_vars`/`marg_vars` are renamed to `given`/`index`,
  matching the `given` keyword used by `idc`/`cidp`/`prob` and the `index` argument used by
  `marginal`.

### New features

- Support of Makie themes: `plot`'s `edge_color` and `edge_label_color` now inherit the active Makie theme's
  `linecolor`/`textcolor` when not given explicitly, so e.g.
  `Makie.set_theme!(Makie.theme_dark())` keeps edges and edge labels visible against a
  dark figure.

- Automatic edge routing via dummy nodes (from Sugiyama) now work with `stretch_to_fig=true`.

- Implement idp and cidp for identifying causal effects from PAGs (Jaber et al. 2022), generalizing id/idc from ADMGs.

- `plot` gains `edge_linestyle`, styling an edge's own line (e.g. dashing `<->` edges to mark latent confounding, as is common in the literature).

- `plot` gains `edge_labels`, `edge_label_color`, `edge_label_fontsize`, `edge_label_font`,
  `edge_label_shift`, and `edge_label_distance` for drawing text along each edge, following
  its own angle.

- `uniform_dag` gains a `counts` keyword (paired with the new
  `uniform_dag_counts`) to reuse a precomputed DP table across repeated
  draws at the same `n` (or smaller).

### Performance improvements

- Improved performance of `all_frontdoor_sets`/`frontdoor_set` by reusing scratch buffers
  across recursive calls and scanning only each node's actual neighbors.
- Improved performance of `all_frontdoor_sets`/`frontdoor_set`'s step that filters out
  candidate nodes unable to satisfy the front-door criterion's third condition, by replacing
  its per-candidate reachability search with a single combined pass, for both `DAG` and `ADMG`.
- Improved performance of `all_iv_sets` by testing membership per candidate node instead
  of per combinatorial subset.
- Improved performance of `possible_joint_parent_sets`/`possible_parent_sets` by avoiding
  an expensive graph rebuild-and-validate per candidate orientation.
- Improved performance of `condition_marginalize` and `ag_to_mag` by using a single-pass
  separator-existence check instead of `minimal_separator`'s full two-pass search.

## [0.6.0] - 2026-09-14

### Breaking changes

- `plot`'s layout-algorithm keywords (e.g. `seed`, `iterations`) must now be passed as
  `layout_kwargs = (; seed = 1)` instead of directly, since `plot` is now backed by a proper
  Makie recipe with a fixed set of attributes.
- `plot` now returns a `FigureAxisPlot` instead of a `Figure`.

### New features

- Added `backdoor_set` (Generalized Backdoor Criterion) for `ADMG`.

- `CausalGraph` now supports `==` and `hash`, comparing graphs structurally (same class,
  nodes, and edges).

- `plot!(ax, cg)` draws a `CausalGraph` into an `Axis` you already own, so multiple graphs
  (or a graph and other plots) can share one `Figure`.

- `plot`/`plot!`'s returned plot is fully reactive: `plt.node_color[] = :red` restyles it
  in place, and node/label sizing keeps fitting the containing `Axis` live, including as
  it's resized.

### Bug fixes

- `is_valid_adjustment`/`all_adjustment_sets` on `ADMG` and `PAG` could wrongly validate an
  adjustment set when a node had two or more bidirected/circle edges to distinct confounders.

- `plot`'s `edge_paths` override for one edge no longer discards automatic per-edge routing
  (e.g. from `layout = :sugiyama`) for the rest of the graph's edges.

### Other changes

- Improved performance of `adjustment_set`.

## [0.5.1] - 2026-09-11

### New features

- Node-set arguments across the package (`x`/`y`/`z`, `include`/`restrict`, `latents`,
  `nodes`, etc.) now also accept a single `Symbol`, not just `Vector{Symbol}`.

### Bug fixes

- `is_valid_iv`/`all_iv_sets` on an `ADMG` could wrongly reject a valid instrument when its own edge into the treatment was bidirected (e.g. `Z <-> X`).

- `possible_parent_sets`/`possible_optimal_adjustment_sets` on an `MPDAG` only checked for a new collider at the target node, so it could wrongly accept a parent orientation that closes a directed cycle elsewhere in the graph.

- `maximal_local_mag`/`possible_local_structures`: Step 2 of the local-structure algorithm looked for a witness edge pointing out of `Vl` instead of into it.

- `meek_closure`/`is_mpdag`: R1 wrongly skipped orientations that would create a new collider, and R4 used the wrong pattern, so both could leave a background-knowledge PDAG under-oriented.

- `pagcauses`/`maximal_local_mag`: could return wrong or spurious adjustment sets. Fixed and validated testing against brute-force approach.

- `is_valid_backdoor`/`all_backdoor_sets` on a `DAG` wrongly accepted any set when `y` was itself a parent of `x`.

- The generalized adjustment criterion's forbidden set (`is_valid_adjustment`/`all_adjustment_sets` on `DAG`/`ADMG`/`AG`/`MAG`/`AbstractPDAG`/`PAG`) excluded `y` instead of `x` from the causal-path nodes before taking descendants.

### Other changes

- Package now compiles under `--trim=safe` (JuliaC).

- Improve documentation.

- `pagcauses` now parallelizes over `Threads.nthreads()` once there are enough candidates to be worth splitting across tasks.

- Improved performance of some adjustment set functions.

## [0.5.0] - 2026-09-05

### Breaking changes

- `cgraph(...; class = T)` is removed. Construct graphs by calling the graph type
  directly instead, e.g. `DAG("A --> B")`, `ADMG("A --> B, A <-> B)`.

### New features

- `plot` now supports `edge_paths`, a `Dict` overriding an edge's drawn route with an explicit polyline instead of `curvature`/automatic routing.
- Added a `:sugiyama` layout method for DAGs. Requries `using Sugiyama`,
  and if loaded is the default for DAGs.

## [0.4.0] - 2026-08-24

### Breaking changes

- `plot`'s `node_shape` `:round`/`:box` are renamed to `:circle`/`:square`.

### New features

- `plot`'s `node_shape` now supports `:ellipse`/`:rect` for label-fit stretching.
- `plot` now supports a `stretch_to_fig_size` to stretch the layout to fill `fig_size`
  instead of following the aspect of the layout.

### Bug fixes

- Fixed `plot` node sizes being shrunk by an unrelated close node pair elsewhere in the graph.
- Fixed `plot`'s automatic edge routing to use all nodes.
- Fixed `plot` clipping a curved edge at the canvas edge.
- Fixed `plot`'s `curvature` being unable to force a straight edge to override the automatic routing. `curvature` now defaults to `nothing` (auto-route) so any explicit value now works correctly.

## [0.3.1] - 2026-08-18

### New features

- `d_separated`, `m_separated`, `minimal_separator` (`DAG`), and the backdoor/frontdoor/adjustment-set functions now accept a `Vector{Symbol}` (in addition to a single `Symbol`) for `x`/`y`, for querying sets of treatments/outcomes.
- Added `id`/`idc` (Shpitser & Pearl's identification algorithm) for `DAG`/`ADMG`.
- Added `possible_parent_sets`, the graph half of the local IDA algorithm, for `AbstractPDAG`.
- Added `backdoor_set` (Generalized Backdoor Criterion, Maathuis & Colombo 2015) for `DAG`, `CPDAG`, `MAG`, and `PAG`.
- Added `possible_optimal_adjustment_sets` (O-set-based IDA) and `possible_joint_parent_sets` (joint-IDA) for `AbstractPDAG`.
- Added `possible_d_sep` (D-SEP) for `AbstractAG`.
- Added `possible_local_structures` and `maximal_local_mag` (Wang, Qin & Zhou 2023) for `PAG`.
- Added `pagcauses` (PAGcauses, Wang, Tao, Qin & Zhou 2025), finding every valid adjustment set for a `PAG` without enumerating MAGs.

- New plot features:
  - `plot` gained `node_shape` (`:round` or `:box`), per node or for the whole graph. Both shapes are fitted to their label but rounded out to equal sides unless the label is oblong, so short labels give circles and squares while long ones give ellipses and rectangles. Edges clip to (and route around) the shape actually drawn.
  - `plot` gained `node_linestyle`, for dashed or dotted node borders.
  - `plot` gained `labels`, overriding the text drawn in each node, so labels can carry spaces, subscripts, or several lines.
  - `plot`'s `layout` keyword now also accepts a `Dict` of positions keyed by node name, not just a `Vector` in `nodes(cg)` order.
  - `plot` gained `curvature`, bowing an edge into an arc by a signed fraction of its length; per edge, per edge type, or for the whole graph. An explicitly curved edge overrides the automatic obstacle routing and parallel-edge fanning.
  - `plot`'s per-edge style `Dict`s accept a `CausalEdge` key (e.g. `bidirected(:X, :Y)`) naming one exact edge, which is what separates the two edges of an `ADMG`'s shared pair. A `(src, dst)` tuple key now names an unordered node pair, matching either way round, so styling no longer requires knowing which way an edge is stored.

### Bug fixes

- Parallel edges are now rejected on construction for every graph class except `UNKNOWN`; previously `cgraph("X --> Y, X --> Y"; class = DAG)` and friends were accepted.
- `possible_ancestors`/`possible_descendants` on `MPDAG` could include nodes only reachable via a partially directed cycle introduced by background knowledge; this also affected `is_valid_adjustment`/`all_adjustment_sets` on `MPDAG`.

## [0.3.0] - 2026-08-10

### Breaking changes

- Removed the built-in `:circle` layout. `layout`/`plot` now require NetworkLayout to be loaded (or bring your own layout to plot), and default to `:stress`.

### New features

- Added `adjustment_set` for `ADMG` and `PAG`, returning the smallest valid adjustment set.
- Added `anteriors`/`posteriors` methods for `ADMG`.
- Extended `condition_marginalize` to accept `ADMG`.
- Added `check_cycles` and `r4` as keyword arguments to `meek_closure`, which can be
  set to help speed it up.
- Added `node_padding` (and `"plot_node_padding"` preference) to control the padding between a node's label and its circle edge.
- Added `arrow_fill` (and `"plot_edge_arrow_fill"` preference) to style arrowheads independently of `edge_color`, including hollow/outline-only arrowheads.
- Added `fig_size` to set the plot's figure size.

### Bug fixes

- `dag_from_pdag` could pick a sink whose undirected neighbors were adjacent to each other but not to the sink's existing parents, which could make it introduce a
  v-structure absent from the input PDAG.

## [0.2.0] - 2026-08-04

### Breaking changes

- Dropped the `simple` keyword argument from `cgraph`.
- Changed default layout to `:stress` once NetworkLayout is loaded.

### New features

- Implement separation for PAGs.

- Extend adjustments to include DAG.

- Add `class = PAG` support to `generate_graph`.

- Make `enumerate_mags` use several threads if available.

### Other changes

- Improved and extended docs, and uses DocumenterCodeBlocks now.

## [0.1.0] - 2026-07-25

Initial release.
