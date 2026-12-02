# [Design](@id design)

This page explains some of the choices behind CausalStructures, and what they mean for
you as a user. You don't need any of it to use the package, but it may answer a few
"why does it work like this?" questions.

## Why are graphs written as strings, not with a macro?

Graphs can be written as strings, as in `ADMG("X --> Y <-- Z, X <-> Z")`. A natural
question is why this isn't a macro, such as `@admg X --> Y <-- Z, X <-> Z`, which would
look like ordinary Julia code instead of text in quotes.

The problem is that the code inside a macro call must still be valid Julia syntax: Julia
parses it *before* the macro ever sees it. `-->` happens to be a Julia operator, but none
of the other edge marks are:

```@repl design
Meta.parse("A --> B")
Meta.parse("A <-> B")
```

The same goes for `---`, `o->`, `o--`, and `o-o`. So a macro could only describe DAGs,
unless we replaced the edge marks with Unicode operators that Julia does parse, such
as `A → B` and `A ↔ B`. These are awkward to type, they don't look like the notation
used in the literature, and there is no operator that looks anything like `o->`.

A string has none of these restrictions, so every graph class can use the same notation:
the one used throughout these docs, in the papers, and in the printed output. You can
even copy the edges of a printed graph straight back into a constructor. Strings are
also ordinary values, so you can build one at runtime or read it from a file.

The downside is that a typo in a string only shows up as an error when the line runs,
not when the code is parsed. Node names are also limited to letters, digits, and
underscores, and cannot start with a digit. If you are generating graphs
programmatically, the edge constructors ([`directed`](@ref), [`bidirected`](@ref), ...)
are usually the better choice, since you don't have to build a string first.

## Why are graphs validated on construction?

Every constructor checks the class's structural constraints: a `DAG` has no cycles,
a `MAG` is ancestral and maximal, and so on. Invalid input throws an error straight away:

```@repl design
using CausalStructures # hide
DAG("A --> B --> A")
```

Algorithms can then rely on these properties without checking them again. More
importantly, a mistake in your graph shows up where you made it, rather than as a
strange result several function calls later.

Validation costs time, and for some classes (such as checking that a `MAG` is maximal) it
is not cheap. If you are constructing very many graphs that you know are valid, the
constructor that takes a node set and an edge vector, e.g.
`DAG(nodes, edges; validate = false)`, can skip it. If you skip validation on a graph
that turns out to be invalid, the results of every later function call are undefined.

The other constructors deliberately don't offer `validate = false`. Without validation,
building a graph is very cheap, so parsing a string would take far longer than building
the graph itself. If you need to skip validation, you want the node-set-and-edge-vector
form anyway, because it is also the fastest. How much validation costs depends a lot on
the class: it is cheap for a DAG, but for a PAG it takes most of the construction time.
See [Constructing graphs](@ref constructing-graphs-benchmark) for numbers.

## [How graphs are stored](@id how-graphs-are-stored)

Every graph in CausalStructures precomputes and stores each node's parents, children,
spouses, and neighbors directly, so [`parents`](@ref), [`children`](@ref),
[`spouses`](@ref), and [`neighbors`](@ref) are effectively ``O(1)`` lookups rather than
scans over the whole edge set. Many higher-level algorithms, including
[`d_separated`](@ref)/[`m_separated`](@ref), [`minimal_separator`](@ref), and
adjustment-set search, are built on these primitive operations, so their performance
depends directly on the efficiency of these basic queries.

This is the same idea [Graphs.jl](https://github.com/JuliaGraphs/Graphs.jl) uses for directed graphs. A `SimpleDiGraph` stores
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
