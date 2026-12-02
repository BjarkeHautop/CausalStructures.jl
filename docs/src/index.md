```@meta
CurrentModule = CausalStructures
```

# CausalStructures.jl

CausalStructures.jl is a Julia package for causal graphs and causal
inference. It provides graph representations for the structures used in
causal inference, along with algorithms for graphical queries, causal
identification, and transformations between graph classes.

## Installation

```julia
import Pkg
Pkg.add("CausalStructures")
```

## Where to start

- **New to causal graphs?** [Why Causal Graphs?](@ref why-causal-graphs) explains what
  they are and why they matter, using a small example you can run.
- **Know DAGs, new to the package?** [Getting Started](@ref) is a quick tour of the
  core functions.
- **Know DAGs, but not the other graph classes?**
  [Equivalence Classes](@ref equivalence-classes-guide) introduces CPDAGs, MPDAGs, MAGs,
  and PAGs, and [Causal Identification](@ref causal-identification-guide) introduces
  ADMGs.
- **Have a specific problem?** Use the table below to find the right graph class, then
  look at the guides in the sidebar or search the [Reference](@ref reference).

## Which graph do I need?

| Your situation | Use |
| -------------- | --- |
| You know the full causal structure | [`DAG`](@ref) |
| ...but some common causes are unmeasured | [`ADMG`](@ref), or [`latent_project`](@ref) a DAG |
| A discovery algorithm gave you a Markov equivalence class, assuming no hidden confounders | [`CPDAG`](@ref) |
| ...and you also know the direction of some edges | [`MPDAG`](@ref) |
| A discovery algorithm gave you an equivalence class that allows hidden confounders | [`PAG`](@ref) |
| A single member of such a class | [`MAG`](@ref) |
| Something else, or you don't want structural checks | [`UNKNOWN`](@ref) |

[Equivalence Classes](@ref equivalence-classes-guide) explains the middle rows in more
detail.

## Supported graph classes

Currently implemented classes form the following type hierarchy:

```text
CausalGraph
    ├─ DAG            Directed Acyclic Graph
    ├─ UG             Undirected Graph
    ├─ AbstractPDAG   All Partially Directed Acyclic Graphs
    │  ├─ PDAG        Partially Directed Acyclic Graph
    │  ├─ CPDAG       Completed Partially Directed Acyclic Graph
    │  └─ MPDAG       Maximally Oriented Partially Directed Acyclic Graph
    ├─ ADMG           Acyclic Directed Mixed Graph
    ├─ AbstractAG     All Ancestral Graphs
    │  ├─ AG          Ancestral Graph
    │  └─ MAG         Maximal Ancestral Graph
    ├─ PAG            Partial Ancestral Graph
    └─ UNKNOWN        No structural constraints
```

You can use [`UNKNOWN`](@ref) for graph classes that aren't supported yet. Each graph is validated against its class's constraints when you construct it, and an invalid graph throws an error.

The following edge types exist:

- `directed(:A, :B)` for `A --> B`
- `undirected(:A, :B)` for `A --- B`
- `bidirected(:A, :B)` for `A <-> B`
- `partially_directed(:A, :B)` for `A o-> B`
- `partially_undirected(:A, :B)` for `A o-- B`
- `partial(:A, :B)` for `A o-o B`

You can also write the same markers in a string and pass it directly to a graph type's constructor, as shown below.

## Quick start

Construct graphs by specifying edges and the desired graph class. The
quickest way is to write edges directly as a string, using the markers above (`+` fans a marker out to, or in from, several nodes at once):

```@example example
using CausalStructures

dag = DAG("U --> X + M, M --> N, N --> Y, X --> Y")
```

You can also build the edges with constructor calls, which is useful when you create edges programmatically:

```@example example
dag = DAG(
    directed(:U, :X),
    directed(:U, :M),
    directed(:M, :N),
    directed(:N, :Y),
    directed(:X, :Y)
)
```

With a [Makie](https://docs.makie.org/stable/) backend loaded, you can plot any graph (see
the [Plotting guide](@ref plotting-guide)):

```@example example
using CairoMakie

pos = Dict(:U => (0, 1), :X => (0, 0), :M => (1, 1), :N => (2, 1), :Y => (2, 0))
plot(dag; layout = pos)
```

To estimate the causal effect of `X` on `Y` from data, we need to adjust for (condition
on) the right variables. [`adjustment_set`](@ref) finds such a set. By default it
returns the *optimal* adjustment set (the O-set): of all valid sets, it is the one that
gives the most precise estimate [henckel2022graphical](@cite):

```@example example
adjustment_set(dag, :X, :Y; type = :optimal)
```

Adjusting for `N` blocks the confounding path `X <-- U --> M --> N --> Y`. Of the
variables that would block it (`U`, `M`, or `N`), `N` is closest to `Y`, so it explains
the most variation in `Y` and gives the most precise estimate.

If `U` is unobserved, we can project it out to obtain an [`ADMG`](@ref) over the observed
variables. The projection replaces `U` with a bidirected edge `M <-> X` that captures its
confounding effect:

```@example example
admg = latent_project(dag, :U)
plot(admg; layout = pos)
```

We can then list every minimal valid adjustment set, using the generalized adjustment
criterion, which works on graphs with hidden confounders like this one:

```@example example
all_adjustment_sets(admg, :X, :Y)
```

Either `M` or `N` on its own blocks the confounding path `X <-> M --> N --> Y` that `U`
left behind, so both are valid.
