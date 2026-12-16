# Joint generalization of `possible_parent_sets` to a set of intervention
# nodes; see the docstring below for the algorithm.

function _touched_sibling_edges(cg::AbstractPDAG, xs::AbstractVector{Symbol})
    touched = Tuple{Symbol,Symbol}[]
    seen = Set{Tuple{Symbol,Symbol}}()
    for x in xs
        for s in neighbors(cg, x; mode = :undirected)
            key = isless(s, x) ? (s, x) : (x, s)
            key in seen && continue
            push!(seen, key)
            push!(touched, key)
        end
    end
    return touched
end

# `gained[v]` collects the nodes newly directed into `v` by this
# orientation (v may or may not be in `xs`).
function _gained_parents(touched::Vector{Tuple{Symbol,Symbol}}, mask::Int)
    gained = Dict{Symbol,Vector{Symbol}}()
    for (i, (a, b)) in enumerate(touched)
        src, dst = ((mask >> (i - 1)) & 1) == 0 ? (a, b) : (b, a)
        push!(get!(gained, dst, Symbol[]), src)
    end
    return gained
end

function _no_new_collider(cg::AbstractPDAG, gained::Dict{Symbol,Vector{Symbol}})
    for (v, newps) in gained
        fullpa = [parents(cg, v); newps]
        for p in newps, q in fullpa
            p === q && continue
            has_edge(cg, p, q) || return false
        end
    end
    return true
end

# Whether orienting `gained` (p --> v for each (v, newps) ∈ gained, p ∈ newps)
# on top of `cg`'s existing directed edges keeps the directed-edges-only
# subgraph acyclic.
function _make_acyclic_checker(cg::AbstractPDAG)
    B = cg.backend
    n = length(B.nodes)
    base_children = [collect(_children_slice(B, i)) for i = 1:n]

    children = [Int[] for _ = 1:n]
    indegree = Vector{Int}(undef, n)
    queue = Vector{Int}(undef, n)

    return function _acyclic!(gained_pairs::Vector{Tuple{Int,Int}})
        isempty(gained_pairs) && return true

        for i = 1:n
            empty!(children[i])
            append!(children[i], base_children[i])
        end
        for (p, v) in gained_pairs
            push!(children[p], v)
        end

        return _kahn_acyclic!(children, indegree, queue)
    end
end

"""
    possible_joint_parent_sets(cg::AbstractPDAG, xs) ->
        Vector{Vector{Vector{Symbol}}}

Return every locally valid joint parental structure of `xs` implied by `cg`.

`xs` may be a single `Symbol` or an `AbstractVector{Symbol}`.

This is the graph part of joint-IDA ([nandy2017jointida](@citet)),
generalizing [`possible_parent_sets`](@ref) from a single intervention node to
a set of simultaneous interventions.

Every undirected edge incident to at least one node in `xs` is jointly
reoriented, including edges directly between two nodes of `xs`. A candidate
orientation is accepted if it introduces no new v-structure at *any* node that
gains a parent from it (not only at nodes in `xs`: two non-adjacent members of
`xs` directing an edge into the same outside neighbor is also a new
v-structure), and if the result extends to a DAG represented by `cg`.

Each returned entry is a vector of parent sets in the same order as `xs`
(entry `i` is a valid `pa(xs[i])` for that joint orientation). Since a node
`xs[j]` can appear in the parent set of `xs[i]`, comparing entries pairwise
recovers a valid causal ordering among `xs` for that orientation (the ordering
downstream recursive-regression methods like RRC or MCD need); nodes of `xs`
with no directed relation between them in a given entry are left unordered by
that orientation, as either relative order is valid.

# Arguments
- `cg::AbstractPDAG`: the graph to search.
- `xs::Union{Symbol,AbstractVector{Symbol}}`: the intervention node(s).

# Returns
A `Vector{Vector{Vector{Symbol}}}`, one entry per locally valid joint
orientation.

# Examples

```jldoctest
julia> cpdag = CPDAG("X1 --- X2, X1 --- A, X2 --- B, A --> Y, B --> Y");

julia> for pa in possible_joint_parent_sets(cpdag, [:X1, :X2])
           println(pa)
       end
[[:X2], [:B]]
[[:A], [:X1]]
[Symbol[], [:X1]]
[[:X2], Symbol[]]
```

Four of the eight ways to jointly orient the three edges touching `{X1, X2}`
survive: e.g. `A --> X1 --> X2 <-- B` is rejected because it creates a new
v-structure at `X2` between the non-adjacent `X1` and `B`, even though neither
endpoint of that collision is in `xs`.

# References

- [maathuis2009estimating](@citet)
- [nandy2017jointida](@citet)
"""
function possible_joint_parent_sets(
    cg::AbstractPDAG,
    xs::Union{Symbol,AbstractVector{Symbol}},
)
    xs = _as_symbol_vec(xs)
    allunique(xs) || throw(ArgumentError("xs must not contain duplicate nodes"))
    isempty(xs) && throw(ArgumentError("xs must be non-empty"))

    touched = _touched_sibling_edges(cg, xs)
    m = length(touched)
    pa0 = Dict(x => parents(cg, x) for x in xs)

    acyclic! = _make_acyclic_checker(cg)
    gained_pairs = Tuple{Int,Int}[]
    B = cg.backend
    n = length(B.nodes)
    pa_base = [Set{Int}(_parents_slice(B, i)) for i = 1:n]
    ch_base = [Set{Int}(_children_slice(B, i)) for i = 1:n]
    und_base = [Set{Int}(_undirected_slice(B, i)) for i = 1:n]

    results = Vector{Vector{Vector{Symbol}}}()
    for mask = 0:(2^m-1)
        gained = _gained_parents(touched, mask)
        _no_new_collider(cg, gained) || continue

        empty!(gained_pairs)
        for (v, newps) in gained, p in newps
            push!(gained_pairs, (node_index(cg, p), node_index(cg, v)))
        end
        acyclic!(gained_pairs) || continue  # cheap pre-filter, implied by the extension check

        # The local checks miss orientations forced away from xs, so also
        # require a consistent extension of the oriented graph.
        pa = map(copy, pa_base)
        ch = map(copy, ch_base)
        und = map(copy, und_base)
        for (p, v) in gained_pairs
            delete!(und[p], v)
            delete!(und[v], p)
            push!(pa[v], p)
            push!(ch[p], v)
        end
        _dor_tarsi_parents!(pa, ch, und) === nothing && continue

        push!(results, [sort([pa0[x]; get(gained, x, Symbol[])]) for x in xs])
    end
    return results
end

"""
    possible_parent_sets(cg::AbstractPDAG, x::Symbol) -> Vector{Vector{Symbol}}

Return the possible parent sets of `x` implied by `cg`, using the graph-only
half of local IDA (Algorithm 3 of [maathuis2009estimating](@cite)).
For each accepted orientation of the undirected neighbors of `x`, include
`pa(x) ∪ S`, where `S` is the subset oriented into `x`. On `MPDAG`s, acceptance
requires a valid full Meek closure; on `CPDAG`s, the local v-structure check
suffices. This is the `xs = [x]` special case of
[`possible_joint_parent_sets`](@ref).

Unlike [`all_adjustment_sets`](@ref), returns one entry per accepted subset,
not per DAG in the Markov equivalence class.

# Arguments
- `cg::AbstractPDAG`: the graph to search.
- `x::Symbol`: the intervention node.

# Returns
A `Vector{Vector{Symbol}}` of possible parent sets of `x`.

# Examples

```jldoctest
julia> cpdag = CPDAG("X1 --- X2 + X3 + X4, X3 + X4 --> Y");

julia> sort(possible_parent_sets(cpdag, :X1); by = length)
4-element Vector{Vector{Symbol}}:
 []
 [:X2]
 [:X3]
 [:X4]
```

# References

- [maathuis2009estimating](@citet)
- [perkovic2017mpdag](@citet)
"""
function possible_parent_sets(cg::AbstractPDAG, x::Symbol)
    return [only(pa) for pa in possible_joint_parent_sets(cg, [x])]
end
