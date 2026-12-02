# Getting Started

This page is a quick tour of the package using the simplest kind of causal graph, the
directed acyclic graph (DAG). We assume that you have met DAGs and confounders before.
If not, [Why Causal Graphs?](@ref why-causal-graphs) is a gentler starting point. You
don't need to know d-separation yet; we'll introduce it as we go.

## Constructing a graph

Let's build a DAG with a confounder `A` that affects both `X` and `Y`, and a mediator `M` between `X` and `Y`:

```@example quick
using CausalStructures
using CairoMakie
using Sugiyama

dag = DAG("A --> X + Y, X --> M --> Y")
```

!!! note "Validation on construction"

    Every graph is checked against the structural constraints of its class when you construct it. For a DAG, this means all edges are directed (`-->`) and there are no cycles. Let's try to create a DAG with a cycle:

    ```@repl quick
    invalid_dag = DAG("A --> B --> C --> A")
    ```

Since [a picture is worth a thousand words](https://en.wikipedia.org/wiki/A_picture_is_worth_a_thousand_words)[^1]
let's plot our DAG:

[^1]: Especially with causal graphs

```@example quick
pos = Dict(:A => (1, 1), :X => (0, 0), :M => (1, 0), :Y => (2, 0))
plot(dag; layout = pos)
```

Here we placed the nodes by hand. You can also pass a layout algorithm, such as
`layout = :spring`, once you load
[NetworkLayout.jl](https://github.com/JuliaGraphs/NetworkLayout.jl) or
[Sugiyama.jl](https://github.com/BjarkeHautop/Sugiyama.jl). See the
[Plotting](@ref plot-layouts) guide for all options.

## Testing conditional independence

A causal graph doesn't only say what causes what. It also tells us which variables must
be statistically independent, before we have seen any data. For DAGs, the rule for
reading this off the graph is called *d-separation*. Roughly, `X` and `Y` are
d-separated given a set `Z` if every path between them is *blocked* by `Z`. When that
happens, `X` and `Y` are independent given `Z`.

!!! details "When is a path blocked? (click to expand)"

    A path is blocked by `Z` if it contains a node `W` where either:

    - the path passes *through* `W` (`--> W -->`) or *out of* `W` (`<-- W -->`), and
      `W` is in `Z`; or
    - both arrows point *into* `W` (`--> W <--`, so `W` is a *collider*), and neither
      `W` nor any of its descendants is in `Z`.

    The second rule is the surprising one: conditioning on a collider *opens* the path.
    We'll see this in action in [Collider bias](@ref) below.

Let's ask the graph some questions. Are `X` and `Y` independent?

```@example quick
d_separated(dag, :X, :Y)
```

No, there is a directed path `X --> M --> Y`.

If we condition on the mediator `M`, does that make them independent?

```@example quick
d_separated(dag, :X, :Y, :M)
```

Still no, the backdoor path via `A`: `X <-- A --> Y` remains open.

What if we condition on both `A` and `M`?

```@example quick
d_separated(dag, :X, :Y, [:A, :M])
```

Yes, now all paths are blocked.

## Finding adjustment sets

Now suppose we want to estimate the causal effect of `X` on `Y`. The backdoor
path `X <-- A --> Y` introduces confounding bias, so we need to block it by
conditioning on a valid adjustment set.

Let's find one automatically:

```@example quick
adjustment_set(dag, :X, :Y)
```

`{A}`, as expected: it blocks the backdoor path. Notice that it doesn't include the
mediator `M`; adjusting for `M` would block part of the very effect we want to measure.

We can also verify that a specific set is valid:

```@example quick
is_valid_adjustment(dag, :X, :Y, :A)
```

And enumerate all minimal valid adjustment sets:

```@example quick
all_adjustment_sets(dag, :X, :Y)
```

In this case, `{A}` is the only minimal set that blocks the confounding.

## Collider bias

Conditioning on a variable can also open a path. In the M-bias graph below, `M`
is a collider on the path `X <-- U1 --> M <-- U2 --> Y`:

```@example quick
mbias = DAG("U1 --> X + M, U2 --> M + Y, X --> Y")
plot(mbias)
```

`U1` and `U2` are independent, but become dependent once we condition on `M`:

```@example quick
d_separated(mbias, :U1, :U2), d_separated(mbias, :U1, :U2, :M)
```

This means `{M}` is not a valid adjustment set, but the empty set is:

```@example quick
is_valid_adjustment(mbias, :X, :Y, :M), is_valid_adjustment(mbias, :X, :Y, Symbol[])
```

If we also condition on `U1`, the path is blocked, so `{M, U1}` is also valid:

```@example quick
is_valid_adjustment(mbias, :X, :Y, [:M, :U1])
```

## Next steps

This small quick guide barely scratched the surface of what you can do with this package:

- For more on working with DAGs in the context of causal identification, see
  [Causal Identification](@ref causal-identification-guide).
- To learn more about the different graph classes, see
  [Equivalence Classes](@ref equivalence-classes-guide) or the
  [Graph & Edge Types reference](@ref graph-types-reference).
- If you're already familiar with causal graphs, you might instead be interested in [Plotting](@ref plotting-guide) or [Benchmarks](@ref benchmarks).
