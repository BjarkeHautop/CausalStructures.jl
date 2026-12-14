# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Overview

CausalStructures.jl is a causality-first graph package for Julia: each graph class (DAG,
CPDAG, MPDAG, ADMG, MAG, PAG, …) is its own Julia type, structurally validated on
construction, supporting causal queries, identification, and graph transformations.

All source is under `src/`, `include`d in load order from `src/load.jl` (itself `include`d
by `src/CausalStructures.jl`, which holds the export list). Tests live in `test/`.

## Development commands

- **Test**: `julia --project=. -e "using Pkg; Pkg.test()"` (or `julia --project=test test/runtests.jl`)
- **REPL with the project active**: `julia --project=.`
- **Format**: `prek run julia-formatter --all-files` (omit the hook name to run all hooks)
- **Build docs**: `julia --project=docs docs/make.jl`

### Testing via julia-mcp

When the [julia-mcp](https://github.com/aplavin/julia-mcp) server is available,
prefer it over spawning new Julia processes — the session stays alive between
calls, avoiding recompilation. Use `<full path>/test` as `env_path`, load the
runner once with `using TestItemRunner`, then run filtered tests:

- All tests: `@run_package_tests verbose=false`
- By test name: `@run_package_tests verbose=false filter=ti->contains(ti.name, "some name")`
- By filename: `@run_package_tests verbose=false filter=ti->contains(ti.filename, "some-file")`

Without julia-mcp, the same filters work from the command line, but only when run from
inside `test/` (from the repo root the test items fail with `UndefVarError: DAG not
defined`):

```sh
cd test && julia --project=. -e 'using TestItemRunner; @run_package_tests verbose=false filter=ti->contains(ti.filename, "some-file")'
```

Tests are `@testitem`s tagged `:unit` (plotting tests also `:plot`). `CausalStructures` is
available in every test item through TestItemRunner's default imports; other packages
(e.g. `Makie`) are loaded with `using` inside the item. Shared fixtures are
`@testsnippet`s in `test/helper-dag.jl` and `test/helper-mag-to-pag.jl`. `test/Aqua.jl`
and `test/ExplicitImports.jl` run package-quality checks.

## Conventions

- All arrows in comments must use ASCII (e.g. `-->`, `<--`), not Unicode.
- File names use kebab-case.
- Don't use `@inline` — relying on the Julia compiler is better.
- Match the existing code style in `src/`.
- Add or update tests in `test/` for any behavior change.
- Keep public API changes documented — exports live in `src/CausalStructures.jl`.
- Code is formatted with [JuliaFormatter](https://github.com/domluna/JuliaFormatter.jl) per
  `.JuliaFormatter.toml` (4-space indent, 92-col margin). `prek run --all-files` also
  runs markdownlint, yamllint, trailing-whitespace, and CFF validation.
- The public API must compile under `juliac --trim=safe`, checked in CI by the TrimTrace
  workflow. For example, dispatch on a runtime `Symbol` by matching literals (see
  `layout` in `src/io/layout.jl`). Calls the tests don't cover are exercised in
  `trim-check/entry.jl`; allowlisted exceptions are in `test/trim-allow.txt`.
- Never commit changes — the user handles all commits.

## Architecture

### Graph class hierarchy and construction

```text
CausalGraph
├── DAG
├── UG
├── AbstractPDAG
│   ├── PDAG
│   ├── CPDAG
│   └── MPDAG
├── ADMG
├── AbstractAG
│   ├── AG
│   └── MAG
├── PAG
└── UNKNOWN
```

`src/core/` defines this hierarchy and is the load-order-sensitive foundation everything
else builds on: type/backend definitions, edge-kind predicates, per-class constructors
(each graph type is its own constructor, e.g. `DAG(...)` and the string-DSL form
`DAG("A --> B + C")`), node/edge editing, and the structural validation every constructor
runs on construction. Each graph class has its own backend struct using a packed CSR
layout for its adjacency data.

### `src/query/` — traversal and separation

Basic traversal (ancestors, descendants, parents, children, spouses, neighbors,
topological sort, Markov blanket, districts, …), d-separation/m-separation, and the
Definite/Possible-D-SEP routines (for MAGs/PAGs) that the identification layer above
builds on.

### `src/identification/` — adjustment, backdoor, frontdoor, IV, and `id`

Each classical criterion is implemented once per applicable graph class: the generalized
adjustment criterion (GAC) and the generalized backdoor criterion (GBC), both per graph
class. `frontdoor.jl` and `iv.jl` (Brito & Pearl 2002) are independent criteria. `id.jl`
implements the Shpitser & Pearl (2008) `id`/`idc` algorithm for ADMGs, and
`idp.jl`/`cidp.jl` implement its PAG analogues (Jaber et al. 2022). Separately,
`possible-adjustment-sets.jl`/`possible-joint-parent-sets.jl` compute adjustment sets over
MPDAGs under partial background knowledge, and `pagcauses.jl` (Wang, Tao, Qin & Zhou 2025)
generalizes this to PAGs by combining across every locally-consistent MAG.

### `src/transform/` — graph-to-graph transformations

Skeleton/subgraph/moralization and latent-projection utilities are self-contained.
DAG<->CPDAG/MPDAG conversion and Meek-closure orientation work together with background-
knowledge application (required/forbidden edges, per Meek 1995) to orient PDAGs under
constraints. `mag.jl` implements the MAG<->PAG equivalence-class transform (Zhang 2008).
`local-structure.jl` (Wang, Qin & Zhou 2023) and `enumerate-mags.jl` both enumerate MAGs
consistent with a PAG — the former per-vertex, the latter globally — and
`enumerate-dags.jl` is the DAG analogue.

### `src/io/` — generation, simulation, display, layout

Graph generation, data simulation, printing, and exact uniform random DAG sampling
(Kuipers & Moffa 2015) live in `utils.jl` and `uniform-dag.jl`. `layout.jl` delegates to
package extensions in `ext/`: `NetworkLayoutExt` (`:spring`, `:stress`, …) and
`SugiyamaExt` (`:sugiyama`). Plotting (`plot`) lives entirely in `MakieExt`
(`ext/MakieExt/`), which uses whichever layout extension is loaded.

### `src/metrics/` — graph comparison

`hamming.jl` (`hd`, `shd`) compares edges only, across any graph classes.
`confusion.jl` (`confusion`, `confusion_metrics`, `skeleton_fit_test`, Petersen 2025)
gives adjacency and arrowhead precision/recall and the like, plus an exact hypergeometric test
against random guessing.
`separation-distance.jl` (`separation_distance`, Wahl & Runge 2025) compares
implied separations via a class-specific strategy; not symmetric by default.
`sc-metric.jl` (`sc_metric`, `markov_metric`, `faithfulness_metric`) checks
every separation/connection statement up to a conditioning-set order: the
most complete and most expensive comparison. Both require the two graphs to
share one separation notion. `aid.jl` (`aid`, Henckel, Würtzen & Weichwald 2024)
compares graphs by whether adjustment sets read off one are valid in the other.

### Algorithm references

Several files implement one specific published algorithm named in a comment at the top of
the file (Shpitser & Pearl 2008, Brito & Pearl 2002, Zhang 2008, Wang/Tao/Qin/Zhou 2025,
Wang/Qin/Zhou 2023, Kuipers & Moffa 2015, Perković/Textor/Kalisch/Maathuis 2018, …) — check
that comment for the reference rather than relying on this list. PDF copies of several of
these papers are kept in `papers/` for reference.
