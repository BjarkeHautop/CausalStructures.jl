# [Contributing](@id contributing)

Contributions are very welcome, whether that's a bug report, a fix to a typo in these
docs, or a new algorithm. This page explains how the repository is set up and what a
pull request needs. If anything here is unclear or out of date, that's a bug too,
so please [open an issue](https://github.com/BjarkeHautop/CausalStructures.jl/issues)!

## Getting started

Fork the [repository](https://github.com/BjarkeHautop/CausalStructures.jl) on GitHub,
clone your fork, and instantiate the environment:

```bash
git clone https://github.com/<your-username>/CausalStructures.jl.git
cd CausalStructures.jl
julia --project=. -e "using Pkg; Pkg.instantiate()"
```

Plotting and layouts live in package extensions under `ext/`.

## Testing

Tests are [TestItemRunner](https://github.com/julia-vscode/TestItemRunner.jl)
`@testitem`s in `test/`. To run the whole suite:

```bash
julia --project=. -e "using Pkg; Pkg.test()"
```

The full suite takes a while, so while you're working you will usually want to run only
the tests for the file you're changing. You can filter by file name:

```bash
cd test
julia --project=. -e 'using TestItemRunner; @run_package_tests verbose=false filter=ti->contains(ti.filename, "test-iv")'
```

or by test name, with `filter=ti->contains(ti.name, "some name")`.

!!! warning "Run filtered tests from inside `test/`"

    The filtered command only works when run from the `test/` folder. From the
    repository root, every test item fails with `UndefVarError: DAG not defined`, which
    is confusing the first time it happens.

If you use VS Code, the Julia extension also discovers the test items, so you can run
each one from the editor.

Please add or update tests for any change in behavior.

## Formatting and linting

Code is formatted with [JuliaFormatter](https://github.com/domluna/JuliaFormatter.jl)
(4-space indent, 92-column margin, configured in `.JuliaFormatter.toml`). The formatter
and the markdown and YAML linters are set up as hooks in `.pre-commit-config.yaml`, so you
can run all of them with either [prek](https://github.com/j178/prek) or
[pre-commit](https://pre-commit.com/):

```bash
prek run --all-files        # or: pre-commit run --all-files
```

To run the hooks automatically on every commit, run `prek install` (or
`pre-commit install`) once.

## Compiling with `--trim=safe`

The public API is checked to compile under `juliac --trim=safe`, so that it can be used
in small compiled binaries. CI checks this in the TrimTrace workflow, using
[TrimTrace.jl](https://github.com/BjarkeHautop/TrimTrace.jl) to record the calls made
in the test suite and check that each one compiles. In practice, this mostly rules out
dispatching on a runtime value such as a `Symbol`. Instead, match the literals, as
`layout` in `src/io/layout.jl` does.

## Changelog

Please add an entry for every user-visible change under `## Unreleased` in `CHANGELOG.md`.

## Performance notes

The rest of this page is for contributors writing new algorithms. Before applying any
of these tips, benchmark or profile the code to check that they actually make a
difference.

### Skipping validation

Every graph constructor takes `validate::Bool`. You can use `validate=false` if the algorithm is proven to give a valid
graph, e.g. [`dag_to_cpdag`](@ref)'s last step.

```@docs
CausalStructures._build_graph
```

There's a stronger version of the same idea: constructing a graph directly from `(edges, backend)`, bypassing `build_backend` too. This can be useful when the algorithm already has the information needed to construct the backend, so rebuilding it from scratch would be unnecessarily expensive.

For example, [`enumerate_dags`](@ref) assembles `colptr`/`deg`/`rowval` directly from index sets it already knows are sorted, rather than rebuilding the backend from scratch.

### Index-based traversal

[`parents`](@ref), [`children`](@ref), [`spouses`](@ref), and [`neighbors`](@ref) are the public API and work with `Symbol` node names. Internally, algorithm code should not call these in hot loops, since each call involves a dictionary lookup and an array allocation.

Instead, work directly with the backend using `_parents_slice` and related functions. These return a `@view` of node indices into the backend's CSR `rowval` array, avoiding the repeated lookups and allocations.

```@docs
CausalStructures.bucket_slice
CausalStructures._all_nbrs_slice
CausalStructures._parents_slice
CausalStructures._children_slice
CausalStructures._spouses_slice
CausalStructures._undirected_slice
CausalStructures._circle_children_slice
CausalStructures._circle_parents_slice
CausalStructures._circle_undirected_out_slice
CausalStructures._circle_undirected_in_slice
CausalStructures._circle_circle_slice
```
