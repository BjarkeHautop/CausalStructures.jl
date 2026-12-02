# [Equivalence Classes](@id equivalence-classes-guide)

So far we have assumed that you know the causal graph. Often you don't, and you'd like to
learn it from data instead (*causal discovery*). Unfortunately, data alone usually can't
tell you which way every arrow points: `X --> Y` and `X <-- Y` imply exactly the same
independences, so no amount of observational data can tell them apart.

What you can learn from data is therefore a *set* of graphs that all fit equally well, called
an *equivalence class*. This guide covers the graph types that represent such classes,
and shows that you can often still answer causal questions without knowing which member
of the class is the true graph.

```@example ec
using CausalStructures
using CairoMakie
using NetworkLayout
```

## Equivalence classes of DAGs

A [`PDAG`](@ref) (partially directed acyclic graph) is a graph whose edges may be directed or undirected, with no directed cycles. Two [`DAG`](@ref)s are Markov equivalent if and only if they have the same skeleton and the same v-structures (unshielded colliders).

Each Markov equivalence class of DAGs has a unique [`CPDAG`](@ref) (completed partially directed acyclic graph) representation. In a CPDAG, an edge is directed precisely when it has the same orientation in every DAG in the equivalence class; otherwise it remains undirected.

In CausalStructures, all PDAG types are encoded as subtypes of [`AbstractPDAG`](@ref).

Given a DAG, [`dag_to_cpdag`](@ref) computes its CPDAG:

```@example ec
dag = DAG("C --> X, A --> X + Y, Y --> Z")
cpdag = dag_to_cpdag(dag)
pos = Dict(:C => (0, 0), :A => (2, 0), :X => (1, -1), :Y => (3, -1), :Z => (4, -2))
plot(cpdag; layout = pos)
```

The v-structure `C --> X <-- A` appears in every DAG in the equivalence class and therefore remains directed. The edges `A --- Y` and `Y --- Z` are undirected because no v-structure or Meek rule forces their orientation.

[`count_dags`](@ref) tells us how many DAGs are in the class, and
[`enumerate_dags`](@ref) lists them all:

```@example ec
count_dags(cpdag)
```

```@example ec
enumerate_dags(cpdag)
```

When you need one concrete DAG to work with, [`dag_from_pdag`](@ref) picks one:

```@example ec
dag_from_pdag(cpdag)
```

You can compute adjustment sets on a CPDAG, and the result is valid for every DAG in the equivalence class:

```@example ec
all_adjustment_sets(cpdag, :X, :Z)
```

An [`MPDAG`](@ref) (maximally oriented partially directed acyclic graph) can, for instance, arise when background knowledge is incorporated during causal discovery, orienting some edges of a CPDAG.

[`meek_closure`](@ref) propagates all further orientations implied by Meek's rules on a PDAG to obtain an MPDAG:

```@example ec
pdag = PDAG("C --- X, A --> X, A --- Y, Y --> Z")
plot(pdag; layout = pos)
```

```@example ec
mpdag = meek_closure(pdag)
plot(mpdag;
    layout = pos,
    edge_color = Dict((:C, :X) => :crimson),
    linewidth = Dict((:C, :X) => 3),
)
```

Here, `X --- C` was oriented to `X --> C` (in red) using Meek's rules.

All the methods shown above work on any subtype of [`AbstractPDAG`](@ref):

```@example ec
count_dags(pdag)
```

```@example ec
all_adjustment_sets(mpdag, :X, :Z)
```

The PDAG represents two DAGs, and the adjustment sets `{A}` and `{Y}` are valid in both.

!!! note "Only CPDAGs are guaranteed to be extendable"
    Every [`CPDAG`](@ref) represents a non-empty Markov equivalence class, so it
    always admits at least one consistent DAG extension and [`dag_from_pdag`](@ref)
    is guaranteed to succeed. This is not true for a general [`PDAG`](@ref) or
    [`MPDAG`](@ref): being acyclic (and, for an MPDAG, closed under Meek's rules)
    is not sufficient to ensure a consistent extension exists. For example, a
    chordless undirected cycle is a valid PDAG and MPDAG, yet it cannot be oriented
    into a DAG without introducing a new v-structure:

    ```@repl ec
    cg = PDAG("A --- B --- C --- D --- A")
    is_cpdag(cg)
    is_mpdag(cg)
    has_consistent_extension(cg)
    dag_from_pdag(cg)
    ```

## Equivalence classes of MAGs

Maximal Ancestral Graphs ([`MAG`](@ref)s) naturally arise when some common causes are
unobserved: every latent common cause between two observed nodes becomes a bidirected edge (`<->`)
in the MAG.

Edges in a MAG are read differently from edges in a DAG. `A --> B` says that `A` is an
*ancestor* of `B` (a cause, possibly through unobserved variables), not necessarily a
direct cause. `A <-> B` says that neither is an ancestor of the other.

Two MAGs are Markov equivalent if they
encode the same conditional independence structure over the observed variables.

Each Markov equivalence class of MAGs has a unique [`PAG`](@ref) (Partial Ancestral Graph). Like a CPDAG for DAGs, the PAG marks each endpoint with the symbol shared by every MAG in the class. A circle (`o`) at an endpoint means that mark is not invariant; some MAGs in the class have a tail there and others have an arrowhead.

Consider a MAG where `A` and `B` share a hidden common cause, `C` directly causes `B`, and `B` directly causes `D`:

```@example ec
mag = MAG("A <-> B, C --> B --> D")
plot(mag)
```

[`mag_to_pag`](@ref) computes the PAG representing the Markov equivalence class of this MAG, so all MAGs that encode the same conditional independences:

```@example ec
pag = mag_to_pag(mag)
plot(pag)
```

The PAG tells us which parts of the MAG the data could have revealed and which they
couldn't. The arrowheads into `B` are certain: every MAG in the class has edges pointing
into `B` from both `A` and `C`. The circles at `A` and `C` are uncertain: the `A`-`B`
edge could be `A --> B` or `A <-> B`, and similarly for `C`. The `B --> D` edge is
certain too.

!!! details "Why are these marks invariant? (click to expand)"

    `A`, `B`, and `C` form an unshielded collider at `B`: both edges point into `B`, and
    `A` and `C` are non-adjacent. Colliders change which independences hold, so every
    MAG in the class must have the arrowheads into `B`.

    The `B --> D` edge follows from Zhang's orientation rule R1
    [zhang2008completeness](@cite). Since `A` and `D` are non-adjacent and `A o-> B`, an
    arrowhead at `B` on the `B`-`D` edge would make `B` a new collider between the
    non-adjacent `A` and `D`, which isn't in the original MAG. So the tail at `B` is forced in all MAGs.

[`enumerate_mags`](@ref) lets you explore the equivalence class:

```@example ec
enumerate_mags(pag)
```

You can also answer various causal inference questions, see
[PAG Causal Effects](@ref pag-causal-effects-guide) for some
examples.
