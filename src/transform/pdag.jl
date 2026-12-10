# Adapted from caugi:
#   caugi/src/rust/src/graph/pdag/transforms.rs  (dag_from_pdag)
#   caugi/src/rust/src/graph/alg/meek.rs         (meek_closure)
#   caugi/src/rust/src/graph/dag/transforms.rs   (dag_to_cpdag)

"""
    dag_from_pdag(cg::AbstractPDAG) -> DAG

Extend `cg` to a consistent [`DAG`](@ref) by orienting all undirected
edges, using the Dor-Tarsi algorithm.

The algorithm repeatedly finds a potential-sink node `x` (no directed
children, whose undirected neighbors form a clique, and whose undirected
neighbors are each adjacent to every existing parent of `x`), orients all
undirected edges toward `x`, and removes it. Raises an error if no valid DAG
extension exists. The last condition on `x`'s existing parents ensures the
extension has exactly the same v-structures as `cg`.

# Arguments
- `cg::AbstractPDAG`: the graph to extend.

# Returns
The [`DAG`](@ref) extension of `cg`.

# Examples

```jldoctest
julia> pdag = PDAG("A --- B --- C");

julia> dag = dag_from_pdag(pdag)
DAG with 3 nodes and 2 edges:
  nodes: A, B, C
  edges:
    A --> B, B --> C
```

# References

- [dortarsi1992simple](@citet)
- [wienobst21a](@citet)
"""
function dag_from_pdag(cg::AbstractPDAG)
    B = cg.backend
    out_pa = _dor_tarsi_parents(B)
    out_pa === nothing && error("PDAG cannot be extended to a DAG (Dor-Tarsi failed)")

    new_edges = CausalEdge[]
    for i in eachindex(out_pa), p in out_pa[i]
        push!(new_edges, directed(B.nodes[p], B.nodes[i]))
    end

    # validate=false is safe here: Dor-Tarsi only orients toward a sink whose
    # undirected neighbors form a clique, which never creates a cycle.
    return DAG(Set(B.nodes), new_edges; validate = false)
end

"""
    has_consistent_extension(cg::AbstractPDAG) -> Bool

Return `true` if `cg` has a consistent DAG extension: a [`DAG`](@ref) with the
same skeleton and v-structures as `cg` that contains every directed edge of `cg`.
Equivalently, `cg` represents at least one DAG, and [`dag_from_pdag`](@ref)
succeeds on it.

Every [`CPDAG`](@ref) has one, but a [`PDAG`](@ref) or [`MPDAG`](@ref) need not:
being acyclic and closed under Meek's rules does not ensure it.

# Arguments
- `cg::AbstractPDAG`: the graph to check.

# Returns
`true` if a consistent DAG extension exists, `false` otherwise.

# Examples

```jldoctest
julia> has_consistent_extension(MPDAG("A --- B --- C"))
true

julia> has_consistent_extension(MPDAG("A --- B --- C --- D --- A"))
false
```

# References

- [dortarsi1992simple](@citet)
"""
has_consistent_extension(cg::AbstractPDAG) = _dor_tarsi_parents(cg.backend) !== nothing
# A CPDAG represents a non-empty Markov equivalence class by construction.
has_consistent_extension(::CPDAG) = true

# Parent sets of a consistent DAG extension of the PDAG in `B` (same
# v-structures, acyclic), found with Dor-Tarsi, or `nothing` if none exists.
function _dor_tarsi_parents(B::PDAGBackend)
    n = length(B.nodes)
    pa = [Set{Int}(_parents_slice(B, i)) for i = 1:n]
    ch = [Set{Int}(_children_slice(B, i)) for i = 1:n]
    und = [Set{Int}(_undirected_slice(B, i)) for i = 1:n]
    return _dor_tarsi_parents!(pa, ch, und)
end

# Same on explicit parent/child/undirected-neighbor sets, which it consumes.
function _dor_tarsi_parents!(
    pa::Vector{Set{Int}},
    ch::Vector{Set{Int}},
    und::Vector{Set{Int}},
)
    n = length(pa)

    # out_pa[i] accumulates the final parent set for node i (directed edges)
    out_pa = [Set{Int}(copy(pa[i])) for i = 1:n]

    # Condition (a): x has no children. Condition (b): undirected neighbors of
    # x form a clique. Condition (c): every undirected neighbor of x is also
    # adjacent to every existing parent of x (Definition 4.2 in wienobst21a).
    function is_potential_sink(x)
        isempty(ch[x]) || return false

        nbrs = und[x]
        for a in nbrs, b in nbrs
            a == b && continue
            if b ∉ pa[a] && b ∉ ch[a] && b ∉ und[a]
                return false
            end
        end

        if !isempty(nbrs) && !isempty(pa[x])
            for u in nbrs, p in pa[x]
                if p ∉ pa[u] && p ∉ ch[u] && p ∉ und[u]
                    return false
                end
            end
        end

        return true
    end

    removed = falses(n)
    stack = Int[x for x = 1:n if is_potential_sink(x)]
    n_removed = 0

    while !isempty(stack)
        x = pop!(stack)
        (removed[x] || !is_potential_sink(x)) && continue

        nbrs = collect(und[x])
        for u in nbrs
            push!(out_pa[x], u)
        end

        # x's former neighbors are the only nodes whose potential-sink status
        # can change by removing x.
        candidates = copy(pa[x])
        for u in nbrs
            push!(candidates, u)
        end

        for p in pa[x]
            delete!(ch[p], x)
        end
        for u in nbrs
            delete!(und[u], x)
        end
        pa[x] = Set{Int}()
        ch[x] = Set{Int}()
        und[x] = Set{Int}()
        removed[x] = true
        n_removed += 1

        for c in candidates
            is_potential_sink(c) && push!(stack, c)
        end
    end

    return n_removed == n ? out_pa : nothing
end

function _adj_sets(a::Int, b::Int, pa, ch, und)
    return b in pa[a] || b in ch[a] || b in und[a]
end

# `trail` logs every (a, b) orientation made, in order, so `_undo_orient!`
# can reverse them later instead of the recursion copying pa/ch/und per branch.
function _orient_sets!(a::Int, b::Int, und, pa, ch, trail::Vector{Tuple{Int,Int}})
    delete!(und[a], b)
    delete!(und[b], a)
    push!(ch[a], b)
    push!(pa[b], a)
    push!(trail, (a, b))
end

function _has_dir_path_sets(ch, src::Int, tgt::Int)
    src == tgt && return true
    n = length(ch)
    seen = falses(n)
    stack = Int[src]
    while !isempty(stack)
        u = pop!(stack)
        u == tgt && return true
        seen[u] && continue
        seen[u] = true
        for w in ch[u]
            !seen[w] && push!(stack, w)
        end
    end
    return false
end

# Orient a --> b only if the edge is still undirected and, when `check_cycles`,
# doing so won't create a directed cycle. If it would, and `cycle_names` holds the
# node names, throw instead: a rule that fires is implied in every consistent DAG
# extension, so a cycle means there is none.
function _try_orient_sets!(
    a::Int,
    b::Int,
    und,
    pa,
    ch,
    trail::Vector{Tuple{Int,Int}},
    check_cycles::Bool,
    cycle_names = nothing,
)
    b in und[a] || return false
    if check_cycles && _has_dir_path_sets(ch, b, a)
        cycle_names === nothing && return false
        throw(
            ArgumentError(
                "the PDAG has no consistent DAG extension: Meek's rules imply " *
                "$(cycle_names[a]) --> $(cycle_names[b]), which closes a directed cycle",
            ),
        )
    end
    _orient_sets!(a, b, und, pa, ch, trail)
    return true
end

# Close the index-set state pa/ch/und under Meek's rules R1-R4 in place,
# logging every orientation on `trail`.
function _meek_close_sets!(
    pa,
    ch,
    und,
    trail::Vector{Tuple{Int,Int}};
    check_cycles::Bool = true,
    r4::Bool = true,
    cycle_names = nothing,
)
    n = length(pa)
    adjacent(a, b) = _adj_sets(a, b, pa, ch, und)
    try_orient!(a, b) =
        _try_orient_sets!(a, b, und, pa, ch, trail, check_cycles, cycle_names)

    changed = true
    while changed
        changed = false

        # R1: a --> b --- c, a not adj c --> orient b --> c
        for b = 1:n
            (isempty(pa[b]) || isempty(und[b])) && continue
            pb = collect(pa[b])
            for c in collect(und[b])
                any(a -> !adjacent(a, c), pb) || continue
                try_orient!(b, c) && (changed = true)
            end
        end

        # R2: a --- b, ∃w: a --> w --> b --> orient a --> b  (or b --> a)
        for a = 1:n
            for b in collect(und[a])
                if any(w -> b in ch[w], ch[a])
                    try_orient!(a, b) && (changed = true)
                elseif any(w -> a in ch[w], ch[b])
                    try_orient!(b, a) && (changed = true)
                end
            end
        end

        # R3: a --- b, ∃c,d ∈ pa[b]: c not adj d, a --- c, a --- d --> orient a --> b
        for a = 1:n
            for b in collect(und[a])
                pb = collect(pa[b])
                for i in eachindex(pb), j = (i+1):length(pb)
                    c, d = pb[i], pb[j]
                    if !adjacent(c, d) && c in und[a] && d in und[a]
                        if try_orient!(a, b)
                            changed = true
                        end
                        break
                    end
                end
            end
        end

        # R4: a --- b, ∃c: a --- c, c not adj b, ∃d: c --> d --> b, a adj d --> orient a --> b
        if r4
            for a = 1:n
                for b in collect(und[a])
                    fires = false
                    for c in und[a]
                        c == b && continue
                        adjacent(c, b) && continue
                        if any(d -> d in pa[b] && adjacent(a, d), ch[c])
                            fires = true
                            break
                        end
                    end
                    fires && try_orient!(a, b) && (changed = true)
                end
            end
        end
    end
    return pa, ch, und
end

"""
    meek_closure(cg::AbstractPDAG; check_cycles::Bool = true, r4::Bool = true) -> MPDAG

Apply Meek's orientation rules (R1-R4) to `cg` until no further orientations
are implied, returning the resulting [`MPDAG`](@ref).

The rules are sound: an orientation a rule implies is in every consistent DAG
extension of `cg`. When `cg` has a consistent extension (see
[`has_consistent_extension`](@ref)), the closure is therefore unique and does not
depend on the order the rules are applied in. Without one, two rules can orient the
same edge in opposite directions, so the closure is not well defined; if a rule's
orientation would close a directed cycle, `meek_closure` throws (see below), much like
the FAIL of Algorithm 1 in [perkovic2017mpdag](@citet).

The four rules are:
- **R1**: `a --> b --- c`, `a` not adjacent to `c` --> orient `b --> c`
- **R2**: `a --- b`, directed path `a --> w --> b` exists --> orient `a --> b`
- **R3**: `a --- b`, two parents `c, d` of `b` with `c` not adjacent to `d`,
  and `a --- c`, `a --- d` --> orient `a --> b`
- **R4**: `a --- b`, `a --- c`, `c` not adjacent to `b`, `a` adjacent to `d`,
  and a directed path `c --> d --> b` exists --> orient `a --> b`

# Arguments
- `cg::AbstractPDAG`: the graph to close.

# Keywords
- `check_cycles::Bool = true`: when `true`, every candidate orientation is
  verified not to create a directed cycle before being applied, and an orientation
  that would create one throws (see below). This check is
  redundant *if* `cg` is a genuine Meek pattern -- every directed
  edge already justified by an unshielded collider -- since
  Meek's Theorem 3 then guarantees no cycle can arise. With `false`,
  potentially unsafe downstream, since it always returns an MPDAG without
  verifying acyclicity.
- `r4::Bool = true`: whether to apply R4. R4 is only needed when `cg`
  carries directed edges beyond what its own v-structures imply (background
  knowledge).

# Returns
The [`MPDAG`](@ref) resulting from closing `cg` under Meek's rules.

# Throws
- `ArgumentError`: with `check_cycles = true`, if a rule implies an orientation
  that closes a directed cycle. Every DAG consistent with `cg` would contain that
  orientation, so `cg` has no consistent DAG extension and no MPDAG closes it.

# Examples

```jldoctest
julia> pdag = PDAG("A --> B --- C");

julia> result = meek_closure(pdag)
MPDAG with 3 nodes and 2 edges:
  nodes: A, B, C
  edges:
    A --> B, B --> C
```

# References

- [meek1995causal](@citet)
- [perkovic2017mpdag](@citet)
"""
function meek_closure(cg::AbstractPDAG; check_cycles::Bool = true, r4::Bool = true)
    B = cg.backend
    n = length(B.nodes)

    pa = [Set{Int}(_parents_slice(B, i)) for i = 1:n]
    ch = [Set{Int}(_children_slice(B, i)) for i = 1:n]
    und = [Set{Int}(_undirected_slice(B, i)) for i = 1:n]

    _meek_close_sets!(
        pa,
        ch,
        und,
        Tuple{Int,Int}[];
        check_cycles,
        r4,
        cycle_names = B.nodes,
    )

    new_edges = CausalEdge[]
    seen_und = Set{Tuple{Int,Int}}()
    for i = 1:n
        for p in pa[i]
            push!(new_edges, directed(B.nodes[p], B.nodes[i]))
        end
        for u in und[i]
            key = minmax(i, u)
            key in seen_und && continue
            push!(seen_und, key)
            push!(new_edges, undirected(B.nodes[key[1]], B.nodes[key[2]]))
        end
    end

    # Potentially unsafe if check_cycles = false, but done like this for perf:
    return MPDAG(Set(B.nodes), new_edges; validate = false)
end

"""
    dag_to_cpdag(cg::DAG) -> CPDAG

Return the [`CPDAG`](@ref) representing the Markov equivalence class (MEC) of
`cg`.

The algorithm detects v-structures (unshielded colliders) to determine
compelled edge orientations, builds an initial PDAG from the skeleton, then
applies [`meek_closure`](@ref) to propagate all implied orientations.

# Arguments
- `cg::DAG`: the DAG whose Markov equivalence class to represent.

# Returns
The [`CPDAG`](@ref) representing the MEC of `cg`.

# Examples

```jldoctest
julia> dag = DAG("A --> B");

julia> dag_to_cpdag(dag)
CPDAG with 2 nodes and 1 edge:
  nodes: A, B
  edges:
    A --- B
```

```jldoctest
julia> dag = DAG("C --> X, A --> X + Y, Y --> Z");

julia> dag_to_cpdag(dag)
CPDAG with 5 nodes and 4 edges:
  nodes: A, C, X, Y, Z
  edges:
    A --- Y, C --> X, A --> X, Y --- Z
```
"""
function dag_to_cpdag(cg::DAG)
    B = cg.backend
    n = length(B.nodes)

    adj = [Set{Int}() for _ = 1:n]
    for i = 1:n
        for p in _parents_slice(B, i)
            push!(adj[i], p)
            push!(adj[p], i)
        end
    end

    # V-structure detection: orient a-->b and c-->b whenever a,c are both parents of b
    # but a and c are not adjacent in the skeleton.
    oriented = [Set{Int}() for _ = 1:n]
    for b = 1:n
        pa_b = collect(_parents_slice(B, b))
        for i in eachindex(pa_b)
            for j = (i+1):length(pa_b)
                a, c = pa_b[i], pa_b[j]
                c in adj[a] && continue
                push!(oriented[a], b)
                push!(oriented[c], b)
            end
        end
    end

    # Build initial PDAG: directed edges for compelled v-structure orientations,
    # undirected edges for the remaining skeleton edges.
    edges = CausalEdge[]
    for a = 1:n
        for b in oriented[a]
            push!(edges, directed(B.nodes[a], B.nodes[b]))
        end
    end
    seen_und = Set{Tuple{Int,Int}}()
    for i = 1:n
        for j in adj[i]
            key = minmax(i, j)
            key in seen_und && continue
            push!(seen_und, key)
            (j in oriented[i] || i in oriented[j]) && continue
            push!(edges, undirected(B.nodes[key[1]], B.nodes[key[2]]))
        end
    end

    # validate=false is safe here: directed edges are a subset of the source
    # DAG's edges (only v-structure orientations), so no cycle is possible.
    pdag = PDAG(Set(B.nodes), edges; validate = false)
    result = meek_closure(pdag)
    # validate=false is safe here: v-structures + Meek closure is Chickering's
    # construction of the CPDAG for a DAG's MEC.
    return CPDAG(Set(result.backend.nodes), result.edges; validate = false)
end

"""
    markov_equivalent(cg1::DAG, cg2::DAG) -> Bool

Return `true` if `cg1` and `cg2` belong to the same Markov equivalence class
(MEC), i.e. they encode exactly the same conditional independences.

Two DAGs are Markov equivalent if and only if they share the same skeleton
(undirected adjacency structure) and the same set of v-structures (unshielded
colliders a --> b <-- c with a,c non-adjacent). This is the Verma-Pearl
characterization (Verma & Pearl, 1990).

# Arguments
- `cg1::DAG`: the first graph to compare.
- `cg2::DAG`: the second graph to compare.

# Returns
`true` if `cg1` and `cg2` are Markov equivalent, `false` otherwise.

# Examples

```jldoctest
julia> cg1 = DAG("A --> B --> C");

julia> cg2 = DAG("A <-- B <-- C");

julia> markov_equivalent(cg1, cg2)
true

julia> cg3 = DAG("A --> B <-- C");

julia> markov_equivalent(cg1, cg3)
false
```

# References

- [vermapearl1990equivalence](@citet)
"""
function markov_equivalent(cg1::DAG, cg2::DAG)
    B1, B2 = cg1.backend, cg2.backend
    n = length(B1.nodes)
    length(B2.nodes) != n && return false
    Set(B1.nodes) != Set(B2.nodes) && return false

    adj1 = Dict{Symbol,Set{Symbol}}(v => Set{Symbol}() for v in B1.nodes)
    for i = 1:n
        vi = B1.nodes[i]
        for p in _parents_slice(B1, i)
            push!(adj1[vi], B1.nodes[p])
            push!(adj1[B1.nodes[p]], vi)
        end
    end

    adj2 = Dict{Symbol,Set{Symbol}}(v => Set{Symbol}() for v in B2.nodes)
    for i = 1:n
        vi = B2.nodes[i]
        for p in _parents_slice(B2, i)
            push!(adj2[vi], B2.nodes[p])
            push!(adj2[B2.nodes[p]], vi)
        end
    end

    adj1 != adj2 && return false

    # Collect v-structures as canonical triples (a, b, c) with a < c (by string
    # order) for each graph, then compare.
    _vstructs(B, adj) = begin
        vs = Set{Tuple{Symbol,Symbol,Symbol}}()
        m = length(B.nodes)
        for bi = 1:m
            b = B.nodes[bi]
            pa = [B.nodes[p] for p in _parents_slice(B, bi)]
            for i in eachindex(pa)
                for j = (i+1):length(pa)
                    a, c = pa[i], pa[j]
                    c in adj[a] && continue  # shielded -- not a v-structure
                    key = a < c ? (a, b, c) : (c, b, a)
                    push!(vs, key)
                end
            end
        end
        vs
    end

    return _vstructs(B1, adj1) == _vstructs(B2, adj2)
end

"""
    markov_equivalent(cg1::Union{DAG,AbstractPDAG}, cg2::Union{DAG,AbstractPDAG}) -> Bool

Return `true` if the DAGs represented by `cg1` and `cg2` belong to the same Markov
equivalence class. A [`DAG`](@ref) represents itself; an
[`AbstractPDAG`](@ref) represents its consistent extensions, which all share its
skeleton and v-structures and so lie in one class.

Each `AbstractPDAG` is replaced by a consistent extension
([`dag_from_pdag`](@ref)), which throws if it has none, and the two DAGs are
compared as above. Two [`MPDAG`](@ref)s with different background knowledge are
Markov equivalent when their underlying classes agree.

# Arguments
- `cg1::Union{DAG,AbstractPDAG}`: the first graph to compare.
- `cg2::Union{DAG,AbstractPDAG}`: the second graph to compare.

# Returns
`true` if the classes represented by `cg1` and `cg2` agree, `false` otherwise.

# Examples

```jldoctest
julia> markov_equivalent(DAG("A --> B --> C"), CPDAG("A --- B --- C"))
true

julia> markov_equivalent(CPDAG("A --> B <-- C"), CPDAG("A --- B --- C"))
false

julia> markov_equivalent(MPDAG("A --> B --- C --- A"), CPDAG("A --- B --- C --- A"))
true
```
"""
markov_equivalent(cg1::Union{DAG,AbstractPDAG}, cg2::Union{DAG,AbstractPDAG}) =
    markov_equivalent(_mec_representative(cg1), _mec_representative(cg2))

_mec_representative(cg::DAG) = cg
_mec_representative(cg::AbstractPDAG) = dag_from_pdag(cg)

"""
    ag_to_mag(cg::AG) -> MAG

Convert an [`AG`](@ref) to a Markov equivalent [`MAG`](@ref) by adding edges
between every pair of non-adjacent nodes that cannot be m-separated by any
subset of the remaining nodes.

For each non-separable pair (u, v), the edge type is determined by the
ancestor relationship in the current graph:
- u ancestor of v --> add u --> v
- v ancestor of u --> add v --> u
- Neither --> add u <-> v (bidirected)

Edges are added one at a time and the graph is re-evaluated after each addition,
since each new edge can change m-separation and ancestor relationships.

# Arguments
- `cg::AG`: the graph to convert.

# Returns
A Markov equivalent [`MAG`](@ref).

# Examples

```jldoctest
julia> ag = AG("A --> B --> C");

julia> ag_to_mag(ag)
MAG with 3 nodes and 2 edges:
  nodes: A, B, C
  edges:
    A --> B, B --> C
```

# References

- [richardsonspirtes2002ancestral](@citet)
"""
function ag_to_mag(cg::AG)
    all_nodes = Set(nodes(cg))
    all_edges = copy(cg.edges)

    while true
        # validate=false is safe here: each added edge follows the ancestral
        # relation in the current graph (Richardson & Spirtes 2002).
        current = AG(all_nodes, all_edges; validate = false)
        B = current.backend
        n = length(B.nodes)

        found = false
        for u = 1:n, v = (u+1):n
            v ∈ _all_nbrs_slice(B, u) && continue
            candidates = [B.nodes[w] for w = 1:n if w != u && w != v]
            _separator_exists(current, B.nodes[u], B.nodes[v]; restrict = candidates) &&
                continue
            u_sym, v_sym = B.nodes[u], B.nodes[v]
            if u_sym ∈ ancestors(current, v_sym)
                push!(all_edges, directed(u_sym, v_sym))
            elseif v_sym ∈ ancestors(current, u_sym)
                push!(all_edges, directed(v_sym, u_sym))
            else
                push!(all_edges, bidirected(u_sym, v_sym))
            end
            found = true
            break
        end

        !found && break
    end

    # validate=false is safe here: the loop only stops once every non-adjacent
    # pair is m-separated, which is exactly MAG maximality.
    return MAG(all_nodes, all_edges; validate = false)
end
