# Breaking changes planned for 2.0

## Identification

- **Merge `id` / `idc` / `idp` / `cidp` into `identify(cg, x, y; given = Symbol[])`.**
  The "conditional" marker is a suffix in `idc` but a prefix in `cidp`, and the
  graph class already selects the algorithm (DAG/ADMG --> Shpitser & Pearl,
  PAG --> Jaber et al.). `prune` stays on the DAG/ADMG methods. Also removes
  `id`, a very collision-prone export name. The four old names are removed.
- **Drop `adjustment_set(cg::DAG; type = :backdoor)`.** It duplicates
  `backdoor_set`, and `type = :minimal` (added in 1.x) now covers `include` /
  `restrict` for adjustment sets.
- **Use one vocabulary for adjustment strategies.** `aid(type = :parent |
  :ancestor | :oset)` and `adjustment_set(type = :parents | :optimal)` name the
  same strategies differently. Proposal: `aid(type = :parents | :ancestors |
  :optimal)`.
- **IV conditioning set.** The IV functions take the conditioning set as a
  positional `w`; `idc`/`cidp`/`condition_marginalize` use a `given` keyword.
  Consider `is_valid_iv(cg, x, y, z; given)` and `all_iv_sets(cg, x, y; given)`.

## Transformations

- **Conversion names.** `X_to_Y` names (`dag_to_cpdag`, `dag_to_mpdag`,
  `mag_to_pag`, `ag_to_mag`) map to a class; the `X_from_Y` names pick a
  representative but read as the reverse direction:
  - `dag_from_pdag` --> `consistent_extension` (pairs with the existing
    `has_consistent_extension`);
  - `mag_from_pag` --> `representative_mag` (or similar).

## Queries

- **`neighbors(cg, n; mode)`.** `:in` duplicates `parents`, `:out` duplicates
  `children`, and `:bidirected` duplicates `spouses`. Drop `mode` and keep
  `neighbors` as "all adjacent"; add `undirected_neighbors` if the undirected
  case is still needed.

## Construction

- **`node(:A)`.** Constructors accept a bare `Symbol` as an isolated node since
  1.x, so `node` is redundant. Remove it.

## Metrics

- **`hd` --> `hamming_distance`.** `shd` is an established name; `hd` is
  cryptic.

## Generation and simulation

- **Random generators.** `generate_graph` selects the class with `class = DAG`;
  `uniform_dag` only makes DAGs. Consider a shared prefix, e.g. `rand_graph` /
  `rand_uniform_dag`.
- **`simulate_data([rng], cg; samples)` --> `simulate_data([rng], cg, n)`.**
  The sample count is required, so make it a positional argument, as in
  `rand(rng, n)` and `generate_graph(rng, n)`. The other keywords
  (`standardize`, `coef_range`, `random_sign`, `error_sd`) stay keywords.

## Plotting

- **#24: pixels for `node_radius`, `arrow_size` and `circle_size`.** Drop
  `_size_unit` and the conversion, and update the docs.
- **`plot` wrapper keywords --> Makie's `figure` / `axis`.** Replace `title`,
  `title_fontsize`, `title_color`, `title_gap`, `outer_margin`, `fig_size` and
  `stretch_to_fig_size` with the `figure = (; ...)` / `axis = (; ...)`
  NamedTuples every Makie `FigureAxisPlot` method takes: `fig_size` -->
  `figure = (; size)`, `outer_margin` --> `figure = (; figure_padding)`,
  `title*` --> `axis = (; title, titlesize, titlecolor, titlegap)`,
  `stretch_to_fig_size = true` --> `axis = (; autolimitaspect = nothing)`.
  The wrapper only supplies defaults (`size = (600, 450)`,
  `autolimitaspect = 1`, hidden decorations/spines).
- **`edge_` prefix on every edge attribute.** `linewidth` --> `edge_linewidth`
  and `curvature` --> `edge_curvature`, matching `edge_color`,
  `edge_linestyle`, `edge_gap`, `edge_paths`. (`arrow_*` / `circle_*` name an
  edge part, like `node_label_*`, and stay.)
- **`circle_size` is ambiguous with `node_shape = :circle`.** Rename to e.g.
  `circle_mark_size` for the `o` endpoint, and add a matching fill attribute
  next to `arrow_fill`: the `o` mark's fill is hard-coded `:white`
  (`draw.jl`), which breaks on dark themes.
- **Node defaults follow the theme.** `node_strokecolor` --> `@inherit
  linecolor`, `node_label_color` --> `@inherit textcolor`, `node_color` -->
  `@inherit backgroundcolor`, as `edge_color` / `edge_label_color` already
  do. Changes default appearance under non-default themes.
- **`node_labels` / `edge_labels` --> `node_label` / `edge_label`** (optional).
  Every other per-node/per-edge attribute is singular yet accepts a `Dict`,
  and the singular makes `node_label_*` read as its sub-attributes.
