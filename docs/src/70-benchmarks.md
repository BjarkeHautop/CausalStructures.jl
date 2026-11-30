# [Benchmarks](@id benchmarks)

## How graphs are stored

Every graph in CausalStructures precomputes and stores each node's parents, children,
spouses, and neighbors directly, so [`parents`](@ref), [`children`](@ref),
[`spouses`](@ref), and [`neighbors`](@ref) are effectively ``O(1)`` lookups rather than
scans over the whole edge set. Many higher-level algorithms, including
[`d_separated`](@ref)/[`m_separated`](@ref), [`minimal_separator`](@ref), and
adjustment-set search, are built on these primitive operations, so their performance
depends directly on the efficiency of these basic queries.

This is the same idea [Graphs.jl](https://juliagraphs.org/Graphs.jl/stable/) uses for directed graphs. A `SimpleDiGraph` stores
both the children and the parents of each node, so both can be looked up directly. CausalStructures extends it to every graph class by giving each node one
*bucket* per kind of neighbor the class allows. A DAG has two buckets (parents and
children), an ADMG three (parents, spouses, children), and a PAG nine, one for each
pair of edge marks such as `o->` or `<-o`. A query for "the spouses of `X`" then reads
one bucket instead of filtering all of `X`'s edges by type.

The buckets are stored in a packed compressed sparse row (CSR) format, i.e. a single
vector holding the neighbors of every node, with offsets marking where each node's
buckets start. This uses less memory than storing a separate vector per node, and
queries are equally fast. The downside is that the graph cannot be modified in place,
so [`add_edges`](@ref), [`remove_edges`](@ref), [`add_nodes`](@ref), and
[`remove_nodes`](@ref) construct a new graph[^backends]. When making several changes,
pass them in one call, e.g. `add_edges(g, e1, e2, e3)`.

[^backends]: Adjacency lists would allow cheap in-place edits at the cost of more
    memory. Supporting several storage backends, so you can pick the one suited to
    your workload, may be added in the future.

```@example bench
using CausalStructures
using BenchmarkTools
using StableRNGs
```

## Queries stay fast as graphs grow

Single-hop queries such as [`children`](@ref) are just slice lookups, so their
runtime is essentially unchanged whether the graph has 100 nodes or 10,000:

```@example bench
for n in (100, 1_000, 10_000)
    dag = generate_graph(StableRNG(1), n; p = 5 / n, class = DAG)
    x = Symbol("V", n ÷ 2)
    t = @benchmark children($dag, $x) samples = 200 evals = 1
    println(rpad("n=$n", 10), "children: ", median(t))
end
```

These primitives keep more involved queries fast too, on graphs with hundreds
of nodes and across graph classes:

```@example bench
dag = generate_graph(StableRNG(1), 500; p = 0.1, class = DAG)
mag = generate_graph(StableRNG(1), 500; p = 0.01, class = MAG, latents = 20)
x, y = :V10, :V290

rows = [
    ("d_separated (DAG)", () -> d_separated(dag, x, y)),
    ("m_separated (MAG)", () -> m_separated(mag, x, y)),
    ("topological_sort", () -> topological_sort(dag)),
    ("minimal_separator", () -> minimal_separator(dag, x, y)),
    ("markov_blanket", () -> markov_blanket(dag, x)),
]
for (label, f) in rows
    t = @benchmark $f() samples = 200 evals = 1
    println(rpad(label, 20), median(t))
end
```

## Searching for adjustment sets

[`all_backdoor_sets`](@ref), [`all_adjustment_sets`](@ref),
[`all_iv_sets`](@ref), and [`all_frontdoor_sets`](@ref) search subsets of the
candidate universe up to `max_size`, checking each one against the relevant
validity criterion. Consequently, the runtime grows exponentially with
`max_size`:

```@example bench
admg = generate_graph(StableRNG(1), 35; p = 0.15, class = ADMG, latents = 8)
x, y = :V3, :V33

for ms in (2, 3, 4)
    t = @benchmark all_adjustment_sets($admg, $x, $y; minimal = false, max_size = $ms) samples =
        20 evals = 1
    r = all_adjustment_sets(admg, x, y; minimal = false, max_size = ms)
    println("max_size=$ms  ", median(t), "  (", length(r), " sets)")
end
```

## Expensive algorithms

Here we will show the performance of some of the most expensive
algorithms.

### Exact uniform DAG sampling

[`generate_graph`](@ref) uses an Erdős–Rényi model: it samples each edge
independently, which is cheap regardless of `n` but is not uniform over the
space of DAGs. [`uniform_dag`](@ref) instead draws exactly uniformly from all
labeled DAGs on `n` nodes using the recursive enumeration algorithm of
[kuipers2015uniform](@citet).[^1]

```@example bench
for n in (10, 20, 40)
    t = @benchmark uniform_dag(StableRNG(1), $n) samples = 20 evals = 1
    println("n=$n  ", median(t))
end
```

[^1]: Each call in this benchmark computes the counting table from scratch. In
    practice, when drawing several DAGs on `n` or fewer nodes, compute the table
    once with [`uniform_dag_counts`](@ref)`(n)` and pass it to every call as
    `counts`.

### Markov equivalence class enumeration

[`count_dags`](@ref) and [`enumerate_dags`](@ref) operate on a
[`CPDAG`](@ref), [`PDAG`](@ref), or [`MPDAG`](@ref) by considering every DAG in
its Markov equivalence class. The size of that class grows combinatorially with
the number of undirected edges. For example, a clique on ``k`` nodes has
``k!`` consistent orientations, so the class can grow very large very
quickly:

```@example bench
prettyresult(t) =
    string(BenchmarkTools.prettytime(t.time), " / ", BenchmarkTools.prettymemory(t.memory))

for k in (5, 7, 9)
    names = [Symbol("V$i") for i = 1:k]
    clique_edges = [undirected(names[i], names[j]) for i = 1:k for j = (i+1):k]
    pdag = PDAG(clique_edges...)
    c = count_dags(pdag)
    tc = @benchmark count_dags($pdag) samples = 5 evals = 1
    te = @benchmark enumerate_dags($pdag) samples = 5 evals = 1
    println(rpad("k=$k", 6), "DAGs=$c")
    println(rpad("  count_dags:", 20), prettyresult(median(tc)))
    println(rpad("  enumerate_dags:", 20), prettyresult(median(te)))
end
```

[`enumerate_dags`](@ref) must materialize every DAG rather than simply count them, so
it is slower and uses more memory than [`count_dags`](@ref), as the numbers above show.

### MAG equivalence class enumeration

[`enumerate_mags`](@ref) is the PAG/MAG counterpart to [`enumerate_dags`](@ref).
While `enumerate_dags` is fairly efficient via Chickering's recursive pruning,
`enumerate_mags` simply brute-forces every tail/arrowhead assignment for each
circle endpoint in the PAG (`2^k` candidates for `k` circle endpoints), and keeps
the candidates that are valid MAGs with the given PAG as their equivalence class. Thus, it's
considerably more expensive than [`count_dags`](@ref)/[`enumerate_dags`](@ref):

```@example bench
for k in (3, 4, 5)
    names = [Symbol("V$i") for i = 1:k]
    circle_edges = [partial(names[i], names[j]) for i = 1:k for j = (i+1):k]
    pag = PAG(circle_edges...)
    m = length(enumerate_mags(pag))
    t = @benchmark enumerate_mags($pag) samples = 5 evals = 1
    println("k=$k  MAGs=$m  ", median(t))
end
```

!!! tip "Parallel search"
    [`count_dags`](@ref), [`enumerate_dags`](@ref), [`enumerate_mags`](@ref),
    [`pagcauses`](@ref), and the whole `all_*_sets`[^2] family all parallelize
    their search across `Threads.nthreads()` automatically once the problem is
    large enough to benefit.

[^2]: Except for [`all_iv_sets`](@ref), since the candidate check for IV is a trivial lookup, and thus not worth it.

## Comparison to CausalInference.jl

[CausalInference.jl](https://github.com/mschauer/CausalInference.jl) is another Julia
package implementing some of the same identification criteria (DAGs only): the generalized
adjustment criterion, the backdoor criterion, and the frontdoor criterion.

On the tested graphs, CausalStructures enumerates all valid adjustment, backdoor, and frontdoor sets substantially faster than CausalInference.jl. See [`benchmark/README.md`](https://github.com/BjarkeHautop/CausalStructures.jl/blob/main/benchmark/README.md) for the full setup and numbers.
