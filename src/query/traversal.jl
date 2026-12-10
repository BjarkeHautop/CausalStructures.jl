# Graph traversal algorithms
#
# Most algorithms are ported from
# caugi: caugi/src/rust/src/graph/alg/traversal.rs
# But some are original implementations.

"""
    topological_sort(cg::DAG) -> Vector{Symbol}

Return the nodes of `cg` in topological order.

For every directed edge `u --> v` in `cg`, `u` appears before `v` in the
returned vector.

# Arguments
- `cg::DAG`: the graph to sort.

# Returns
The `Vector{Symbol}` of nodes in topological order.

# Examples

```jldoctest
julia> dag = DAG("A <-- B, A --> C");

julia> topological_sort(dag)
3-element Vector{Symbol}:
 :B
 :A
 :C
```

# References

- [kahn1962topological](@citet)
"""
function topological_sort(cg::DAG)
    B = cg.backend
    n = length(B.nodes)

    indegree = zeros(Int, n)
    for i = 1:n
        for child_idx in _children_slice(B, i)
            indegree[child_idx] += 1
        end
    end

    queue = Int[]
    for i = 1:n
        indegree[i] == 0 && push!(queue, i)
    end

    ordering = Symbol[]
    head = 1
    while head <= length(queue)
        i = queue[head]
        head += 1
        push!(ordering, B.nodes[i])
        for child_idx in _children_slice(B, i)
            indegree[child_idx] -= 1
            indegree[child_idx] == 0 && push!(queue, child_idx)
        end
    end

    length(ordering) == n || error("Directed cycle detected in DAG")
    return ordering
end

# Shared stack-based reachability for `ancestors`/`descendants`: both walk a
# single directed bucket (`_parents_slice`/`_children_slice`) backward or
# forward from `node`, differing only in which slice they follow.
function _directed_reach(cg, node::Symbol, slice::F; open::Bool) where {F<:Function}
    B = cg.backend
    n = length(B.nodes)
    node_idx = node_index(cg, node)
    seen = falses(n)
    stack = Int[]
    sizehint!(stack, n)
    for p in slice(B, node_idx)
        if !seen[p]
            seen[p] = true
            push!(stack, p)
        end
    end

    while !isempty(stack)
        idx = pop!(stack)
        for p in slice(B, idx)
            if !seen[p]
                seen[p] = true
                push!(stack, p)
            end
        end
    end

    result = [B.nodes[i] for i in eachindex(seen) if seen[i]]
    return open ? result : [node; result]
end

"""
    ancestors(cg::Union{DAG,AbstractPDAG,ADMG,AbstractAG}, node; open::Bool = true) -> Vector{Symbol}

Return the ancestors of `node` in `cg`: all nodes from which `node` is
reachable by following directed edges forward.

When `open = true` (open definition, default), `node` itself is excluded from
the result. When `open = false` (closed definition), `node` is included. The
default can be changed project-wide via Preferences.jl:
`set_preferences!(CausalStructures, "open" => false)` (restart Julia after).

`node` may also be an `AbstractVector{Symbol}`: the result is then the union over
its members, and `open` excludes or includes every member (with `open = true`,
even a member reached from another member is excluded).

# Arguments
- `cg::Union{DAG,AbstractPDAG,ADMG,AbstractAG}`: the graph to query.
- `node::Union{Symbol,AbstractVector{Symbol}}`: the node(s) whose ancestors to return.

# Keywords
- `open::Bool = true`: whether to exclude `node` from the result.

# Returns
The `Vector{Symbol}` of ancestors.

# Examples

```jldoctest
julia> dag = DAG("A --> B --> C");

julia> ancestors(dag, :A)
Symbol[]

julia> ancestors(dag, :A, open = false)
1-element Vector{Symbol}:
 :A

julia> ancestors(dag, :C)
2-element Vector{Symbol}:
 :A
 :B

julia> ancestors(dag, [:B, :C])  # B is an ancestor of C, but a member of the set
1-element Vector{Symbol}:
 :A
```
"""
function ancestors(
    cg::Union{DAG,AbstractPDAG,ADMG,AbstractAG},
    node::Symbol;
    open::Bool = _OPEN_DEFAULT,
)
    return _directed_reach(cg, node, _parents_slice; open)
end

"""
    descendants(cg::Union{DAG,AbstractPDAG,ADMG,AbstractAG}, node; open::Bool = true) -> Vector{Symbol}

Return the descendants of `node` in `cg`: all nodes reachable from `node` by
following directed edges forward.

When `open = true` (open definition, default), `node` itself is excluded from
the result. When `open = false` (closed definition), `node` is included. The
default can be changed project-wide via Preferences.jl:
`set_preferences!(CausalStructures, "open" => false)` (restart Julia after).

`node` may also be an `AbstractVector{Symbol}`: the result is then the union over
its members, and `open` excludes or includes every member (with `open = true`,
even a member reached from another member is excluded).

# Arguments
- `cg::Union{DAG,AbstractPDAG,ADMG,AbstractAG}`: the graph to query.
- `node::Union{Symbol,AbstractVector{Symbol}}`: the node(s) whose descendants to return.

# Keywords
- `open::Bool = true`: whether to exclude `node` from the result.

# Returns
The `Vector{Symbol}` of descendants.

# Examples

```jldoctest
julia> dag = DAG("A --> B --> C");

julia> descendants(dag, :A)
2-element Vector{Symbol}:
 :B
 :C

julia> descendants(dag, :C)
Symbol[]

julia> descendants(dag, :A, open = false)
3-element Vector{Symbol}:
 :A
 :B
 :C
```
"""
function descendants(
    cg::Union{DAG,AbstractPDAG,ADMG,AbstractAG},
    node::Symbol;
    open::Bool = _OPEN_DEFAULT,
)
    return _directed_reach(cg, node, _children_slice; open)
end

"""
    exogenous_nodes(cg::Union{DAG,ADMG,AG}) -> Vector{Symbol}
    exogenous_nodes(cg::Union{AbstractPDAG,UG}; undirected_as_parents = false) -> Vector{Symbol}

Return all exogenous nodes in `cg`: nodes with no incoming directed edges.

For [`AbstractPDAG`](@ref) and [`UG`](@ref), the `undirected_as_parents` keyword
controls how undirected edges are treated. When `true`, a node incident to any
undirected edge is not considered exogenous. A [`UG`](@ref) has no directed edges,
so by default every node is exogenous, and with `undirected_as_parents = true` only
the isolated nodes are.

# Arguments
- `cg`: the graph to query.

# Keywords
- `undirected_as_parents::Bool = false`: whether to treat undirected edges as
  (possible) parents. Only for [`AbstractPDAG`](@ref) and [`UG`](@ref).

# Returns
The `Vector{Symbol}` of exogenous nodes.

# Examples

```jldoctest
julia> dag = DAG("A --> B --> C");

julia> exogenous_nodes(dag)
1-element Vector{Symbol}:
 :A

julia> ug = UG("A --- B, C");

julia> exogenous_nodes(ug)
3-element Vector{Symbol}:
 :A
 :B
 :C

julia> exogenous_nodes(ug, undirected_as_parents = true)  # only the isolated node C
1-element Vector{Symbol}:
 :C

julia> pdag = PDAG("A --> B --- C");

julia> exogenous_nodes(pdag)
2-element Vector{Symbol}:
 :A
 :C

julia> exogenous_nodes(pdag, undirected_as_parents = true)
1-element Vector{Symbol}:
 :A
```
"""
function exogenous_nodes end

function exogenous_nodes(cg::Union{DAG,ADMG,AbstractAG})
    B = cg.backend
    return [B.nodes[i] for i in eachindex(B.nodes) if isempty(_parents_slice(B, i))]
end

function exogenous_nodes(cg::UG; undirected_as_parents::Bool = false)
    B = cg.backend
    undirected_as_parents || return copy(B.nodes)
    return [B.nodes[i] for i in eachindex(B.nodes) if isempty(_undirected_slice(B, i))]
end

function exogenous_nodes(cg::AbstractPDAG; undirected_as_parents::Bool = false)
    B = cg.backend
    exogenous = Symbol[]
    for i in eachindex(B.nodes)
        isempty(_parents_slice(B, i)) || continue
        undirected_as_parents && !isempty(_undirected_slice(B, i)) && continue
        push!(exogenous, B.nodes[i])
    end
    return exogenous
end

# b-possibly-causal reachability (Definition 3.1/3.3, Perković, Kalisch &
# Maathuis 2017/2018): a path V0,...,Vk is b-possibly-causal iff no edge
# Vi <- Vj exists anywhere in the graph for i < j. Naive "children/parents +
# undirected" reachability only checks consecutive steps, which is unsound on
# MPDAG (background knowledge can create a partially directed cycle not on
# the path itself). By Lemma 3.6 an unshielded witness path always exists
# when any does, and for unshielded paths the all-pairs check collapses to
# consecutive steps (Lemma 3.5) -- so this backtracks over unshielded paths
# rather than doing a single visited-set BFS/DFS.
function _b_possibly_causal_unshielded_extend(
    B::PDAGBackend,
    path::Vector{Int},
    pred::Int,
    w::Int,
)
    w in path && return false
    for u in path
        u == pred && continue
        w in _all_nbrs_slice(B, u) && return false
    end
    return true
end

function _b_possibly_causal_reachable(
    B::PDAGBackend,
    x::Int,
    forward::F;
    excluded::BitVector = falses(length(B.nodes)),
    avoid::BitVector = falses(length(B.nodes)),
) where {F<:Function}
    n = length(B.nodes)
    reach = falses(n)
    path = [x]
    _b_possibly_causal_dfs!(reach, path, B, x, forward, excluded, avoid)
    return reach
end

function _b_possibly_causal_dfs!(
    reach::BitVector,
    path::Vector{Int},
    B::PDAGBackend,
    v::Int,
    forward::F,
    excluded::BitVector,
    avoid::BitVector,
) where {F<:Function}
    for w in forward(B, v)
        (avoid[w] || (v == path[1] && excluded[w])) && continue
        _b_possibly_causal_unshielded_extend(B, path, v, w) || continue
        reach[w] = true
        push!(path, w)
        _b_possibly_causal_dfs!(reach, path, B, w, forward, excluded, avoid)
        pop!(path)
    end
    for w in _undirected_slice(B, v)
        avoid[w] && continue
        _b_possibly_causal_unshielded_extend(B, path, v, w) || continue
        reach[w] = true
        push!(path, w)
        _b_possibly_causal_dfs!(reach, path, B, w, forward, excluded, avoid)
        pop!(path)
    end
    return nothing
end

"""
    possible_ancestors(cg::AbstractPDAG, node; open::Bool = true) -> Vector{Symbol}

Return the possible ancestors of `node` in `cg`: all nodes `V` with a
**b-possibly directed path** from `V` to `node`.

A b-possibly directed path (Perković, Kalisch & Maathuis 2017/2018) is a path on
which no node, however far back, has a directed edge into an earlier node on the
path. For [`CPDAG`](@ref) this reduces to the simpler "no edge compelled away from
`node`" rule (checking only consecutive steps suffices there, Meek 1995, Lemma 1);
for [`MPDAG`](@ref) checking only consecutive steps is unsound, since background
knowledge can create partially directed cycles.

For a [`CPDAG`](@ref) or [`MPDAG`](@ref), these are the nodes that are an ancestor
of `node` in at least one DAG it represents. For a [`PDAG`](@ref) not closed under
Meek's rules, they need not be; call [`meek_closure`](@ref) first.

When `open = true` (default), `node` itself is excluded. When `open = false`
(closed definition), `node` is included. The default can be changed via
Preferences.jl: `set_preferences!(CausalStructures, "open" => false)`.

`node` may also be an `AbstractVector{Symbol}`: the result is then the union over
its members, and `open` excludes or includes every member (with `open = true`,
even a member reached from another member is excluded).

# Arguments
- `cg::AbstractPDAG`: the graph to query.
- `node::Union{Symbol,AbstractVector{Symbol}}`: the node(s) whose possible ancestors to return.

# Keywords
- `open::Bool = true`: whether to exclude `node` from the result.

# Returns
The `Vector{Symbol}` of possible ancestors.

# Examples

```jldoctest
julia> cpdag = CPDAG("A --- B --- C");

julia> ancestors(cpdag, :C)
Symbol[]

julia> possible_ancestors(cpdag, :C)
2-element Vector{Symbol}:
 :A
 :B

julia> mpdag = MPDAG("A --- B --- C --- D --- A, D --> B");

julia> :B in possible_ancestors(mpdag, :D)  # B --> ... --> D would create a cycle with D --> B
false
```

# References

- [perkovic2018complete](@citet)
- [perkovic2017mpdag](@citet)
"""
function possible_ancestors(cg::AbstractPDAG, node::Symbol; open::Bool = _OPEN_DEFAULT)
    B = cg.backend
    node_idx = node_index(cg, node)
    reach = _b_possibly_causal_reachable(B, node_idx, _parents_slice)
    result = [B.nodes[i] for i in eachindex(reach) if reach[i]]
    return open ? result : [node; result]
end

"""
    possible_descendants(cg::AbstractPDAG, node; open::Bool = true) -> Vector{Symbol}

Return the possible descendants of `node` in `cg`: all nodes `V` with a
**b-possibly directed path** from `node` to `V`.

A b-possibly directed path (Perković, Kalisch & Maathuis 2017/2018) is a path on
which no node, however far along, has a directed edge into an earlier node on the
path. For [`CPDAG`](@ref) this reduces to the simpler "no edge compelled away from
`node`" rule (checking only consecutive steps suffices there, Meek 1995, Lemma 1);
for [`MPDAG`](@ref) checking only consecutive steps is unsound, since background
knowledge can create partially directed cycles.

For a [`CPDAG`](@ref) or [`MPDAG`](@ref), these are the nodes that are a descendant
of `node` in at least one DAG it represents. For a [`PDAG`](@ref) not closed under
Meek's rules, they need not be; call [`meek_closure`](@ref) first.

When `open = true` (default), `node` itself is excluded. When `open = false`
(closed definition), `node` is included. The default can be changed via
Preferences.jl: `set_preferences!(CausalStructures, "open" => false)`.

`node` may also be an `AbstractVector{Symbol}`: the result is then the union over
its members, and `open` excludes or includes every member (with `open = true`,
even a member reached from another member is excluded).

# Arguments
- `cg::AbstractPDAG`: the graph to query.
- `node::Union{Symbol,AbstractVector{Symbol}}`: the node(s) whose possible descendants to return.

# Keywords
- `open::Bool = true`: whether to exclude `node` from the result.

# Returns
The `Vector{Symbol}` of possible descendants.

# Examples

```jldoctest
julia> cpdag = CPDAG("A --- B --- C");

julia> descendants(cpdag, :A)
Symbol[]

julia> possible_descendants(cpdag, :A)
2-element Vector{Symbol}:
 :B
 :C

julia> mpdag = MPDAG("A --- B --- C --- D --- A, D --> B");

julia> :D in possible_descendants(mpdag, :B)  # B --> ... --> D would create a cycle with D --> B
false
```

# References

- [perkovic2018complete](@citet)
- [perkovic2017mpdag](@citet)
"""
function possible_descendants(cg::AbstractPDAG, node::Symbol; open::Bool = _OPEN_DEFAULT)
    B = cg.backend
    node_idx = node_index(cg, node)
    reach = _b_possibly_causal_reachable(B, node_idx, _children_slice)
    result = [B.nodes[i] for i in eachindex(reach) if reach[i]]
    return open ? result : [node; result]
end

"""
    possible_ancestors(cg::PAG, node; open::Bool = true) -> Vector{Symbol}

Return the possible ancestors of `node` in `cg`: all nodes `V` for which there
exists at least one MAG in the equivalence class represented by `cg` in which
`V` is an ancestor of `node`.

`V` is a possible ancestor of `node` if there is a **possibly directed path**
from `V` to `node`: a path where no edge has an arrowhead at the source side of
each step. Each step traverses a neighbor whose far-mark (the mark at the
neighbor's endpoint) is not an arrowhead: parents (`<--`), undirected (`---`),
circle-parents (`<-o`), circle-undirected-out (`o--`), and circle-circle
(`o-o`) edges all qualify. Spouses (`<->`), children (`-->`), and
circle-children (`o->`) are excluded because the far-mark is a fixed arrowhead.
Circle-undirected-in (`--o`) edges are also excluded: the near-mark is an
invariant tail, so the neighbor can never be an ancestor of `node` through that
edge in any MAG.

When `open = true` (default), `node` itself is excluded. When `open = false`
(closed definition), `node` is included. The default can be changed via
Preferences.jl: `set_preferences!(CausalStructures, "open" => false)`.

`node` may also be an `AbstractVector{Symbol}`: the result is then the union over
its members, and `open` excludes or includes every member (with `open = true`,
even a member reached from another member is excluded).

# Arguments
- `cg::PAG`: the graph to query.
- `node::Union{Symbol,AbstractVector{Symbol}}`: the node(s) whose possible ancestors to return.

# Keywords
- `open::Bool = true`: whether to exclude `node` from the result.

# Returns
The `Vector{Symbol}` of possible ancestors.

# Examples

```jldoctest
julia> pag = PAG("A o-> B <-o C");

julia> sort(possible_ancestors(pag, :B))
2-element Vector{Symbol}:
 :A
 :C

julia> possible_ancestors(pag, :A)
Symbol[]
```

# References

- [perkovic2018complete](@citet)
"""
function possible_ancestors(cg::PAG, node::Symbol; open::Bool = _OPEN_DEFAULT)
    B = cg.backend
    n = length(B.nodes)
    node_idx = node_index(cg, node)
    seen = falses(n)
    seen[node_idx] = true
    stack = Int[]
    sizehint!(stack, n)
    function _enqueue_possible_parents!(idx)
        for nb in _parents_slice(B, idx)                    # X <-- Y  far=Tail
            seen[nb] || (seen[nb] = true; push!(stack, nb))
        end
        for nb in _undirected_slice(B, idx)                 # X --- Y  far=Tail
            seen[nb] || (seen[nb] = true; push!(stack, nb))
        end
        for nb in _circle_parents_slice(B, idx)             # X <-o Y  far=Circle
            seen[nb] || (seen[nb] = true; push!(stack, nb))
        end
        for nb in _circle_undirected_out_slice(B, idx)      # X o-- Y  far=Tail
            seen[nb] || (seen[nb] = true; push!(stack, nb))
        end
        for nb in _circle_circle_slice(B, idx)              # X o-o Y  far=Circle
            seen[nb] || (seen[nb] = true; push!(stack, nb))
        end
    end
    _enqueue_possible_parents!(node_idx)
    while !isempty(stack)
        _enqueue_possible_parents!(pop!(stack))
    end
    seen[node_idx] = false
    result = [B.nodes[i] for i in eachindex(seen) if seen[i]]
    return open ? result : [node; result]
end

"""
    possible_descendants(cg::PAG, node; open::Bool = true) -> Vector{Symbol}

Return the possible descendants of `node` in `cg`: all nodes `V` for which
there exists at least one MAG in the equivalence class represented by `cg` in
which `V` is a descendant of `node`.

`V` is a possible descendant of `node` if there is a **possibly directed path**
from `node` to `V`: a path where no edge has an arrowhead at the source side of
each step. Each step traverses a neighbor where the near-mark at the current
node is not an arrowhead: children (`-->`), undirected (`---`),
circle-children (`o->`), circle-undirected-in (`--o`), and circle-circle
(`o-o`) edges all qualify. Parents (`<--`), spouses (`<->`), and
circle-parents (`<-o`) are excluded because the near-mark is a fixed arrowhead.
Circle-undirected-out (`o--`) edges are also excluded: the far-mark is an
invariant tail, so `node` can never be an ancestor of the neighbor through that
edge in any MAG.

When `open = true` (default), `node` itself is excluded. When `open = false`
(closed definition), `node` is included. The default can be changed via
Preferences.jl: `set_preferences!(CausalStructures, "open" => false)`.

`node` may also be an `AbstractVector{Symbol}`: the result is then the union over
its members, and `open` excludes or includes every member (with `open = true`,
even a member reached from another member is excluded).

# Arguments
- `cg::PAG`: the graph to query.
- `node::Union{Symbol,AbstractVector{Symbol}}`: the node(s) whose possible descendants to return.

# Keywords
- `open::Bool = true`: whether to exclude `node` from the result.

# Returns
The `Vector{Symbol}` of possible descendants.

# Examples

```jldoctest
julia> pag = PAG("A o-> B <-o C");

julia> possible_descendants(pag, :A)
1-element Vector{Symbol}:
 :B

julia> possible_descendants(pag, :B)
Symbol[]
```

# References

- [perkovic2018complete](@citet)
"""
function possible_descendants(cg::PAG, node::Symbol; open::Bool = _OPEN_DEFAULT)
    B = cg.backend
    n = length(B.nodes)
    node_idx = node_index(cg, node)
    seen = falses(n)
    seen[node_idx] = true
    stack = Int[]
    sizehint!(stack, n)
    function _enqueue_possible_children!(idx)
        for nb in _children_slice(B, idx)                   # X --> Y  near=Tail
            seen[nb] || (seen[nb] = true; push!(stack, nb))
        end
        for nb in _undirected_slice(B, idx)                 # X --- Y  near=Tail
            seen[nb] || (seen[nb] = true; push!(stack, nb))
        end
        for nb in _circle_children_slice(B, idx)            # X o-> Y  near=Circle
            seen[nb] || (seen[nb] = true; push!(stack, nb))
        end
        for nb in _circle_undirected_in_slice(B, idx)       # X --o Y  near=Tail
            seen[nb] || (seen[nb] = true; push!(stack, nb))
        end
        for nb in _circle_circle_slice(B, idx)              # X o-o Y  near=Circle
            seen[nb] || (seen[nb] = true; push!(stack, nb))
        end
    end
    _enqueue_possible_children!(node_idx)
    while !isempty(stack)
        _enqueue_possible_children!(pop!(stack))
    end
    seen[node_idx] = false
    result = [B.nodes[i] for i in eachindex(seen) if seen[i]]
    return open ? result : [node; result]
end

"""
    anteriors(cg::Union{DAG,ADMG,AbstractPDAG,AbstractAG}, node; open::Bool = true) -> Vector{Symbol}

Return the anteriors of `node` in `cg`: all nodes from which `node` is reachable
by following directed edges backward or traversing undirected edges.

For a [`DAG`](@ref) or [`ADMG`](@ref), anteriors are equivalent to
[`ancestors`](@ref) (no undirected edges exist). For [`AbstractPDAG`](@ref) and
[`AbstractAG`](@ref), undirected edges extend the reachable set beyond strict
ancestors.

When `open = true` (open definition, default), `node` itself is excluded from
the result. When `open = false` (closed definition), `node` is included. The
default can be changed project-wide via Preferences.jl:
`set_preferences!(CausalStructures, "open" => false)` (restart Julia after).

`node` may also be an `AbstractVector{Symbol}`: the result is then the union over
its members, and `open` excludes or includes every member (with `open = true`,
even a member reached from another member is excluded).

# Arguments
- `cg::Union{DAG,ADMG,AbstractPDAG,AbstractAG}`: the graph to query.
- `node::Union{Symbol,AbstractVector{Symbol}}`: the node(s) whose anteriors to return.

# Keywords
- `open::Bool = true`: whether to exclude `node` from the result.

# Returns
The `Vector{Symbol}` of anteriors.

# Examples

```jldoctest
julia> dag = DAG("A --> B --> C");

julia> anteriors(dag, :C)  # same as ancestors for a DAG
2-element Vector{Symbol}:
 :A
 :B

julia> pdag = PDAG("A --> B --- C");

julia> anteriors(pdag, :A)
Symbol[]

julia> anteriors(pdag, :C)  # C reaches B via undirected edge, then A via directed
2-element Vector{Symbol}:
 :A
 :B
```
"""
anteriors(cg::DAG, node::Symbol; open::Bool = _OPEN_DEFAULT) = ancestors(cg, node; open)

anteriors(cg::ADMG, node::Symbol; open::Bool = _OPEN_DEFAULT) = ancestors(cg, node; open)

# Shared reachability for `anteriors`/`posteriors`.
function _directed_undirected_reach(
    cg,
    node::Symbol,
    slice::F;
    open::Bool,
) where {F<:Function}
    B = cg.backend
    n = length(B.nodes)
    node_idx = node_index(cg, node)
    seen = falses(n)
    seen[node_idx] = true  # sentinel: prevents re-enqueuing via undirected edges
    stack = Int[]
    sizehint!(stack, n)
    for p in slice(B, node_idx)
        if !seen[p]
            seen[p] = true
            push!(stack, p)
        end
    end
    for u in _undirected_slice(B, node_idx)
        if !seen[u]
            seen[u] = true
            push!(stack, u)
        end
    end

    while !isempty(stack)
        idx = pop!(stack)
        for p in slice(B, idx)
            if !seen[p]
                seen[p] = true
                push!(stack, p)
            end
        end
        for u in _undirected_slice(B, idx)
            if !seen[u]
                seen[u] = true
                push!(stack, u)
            end
        end
    end

    seen[node_idx] = false  # clear sentinel so node doesn't appear in result
    result = [B.nodes[i] for i in eachindex(seen) if seen[i]]
    return open ? result : [node; result]
end

function anteriors(
    cg::Union{AbstractPDAG,AbstractAG},
    node::Symbol;
    open::Bool = _OPEN_DEFAULT,
)
    return _directed_undirected_reach(cg, node, _parents_slice; open)
end

"""
    posteriors(cg::Union{DAG,ADMG,AbstractPDAG,AbstractAG}, node; open::Bool = true) -> Vector{Symbol}

Return the posteriors of `node` in `cg`: all nodes reachable from `node` by
following directed edges forward or traversing undirected edges.

For a [`DAG`](@ref) or [`ADMG`](@ref), posteriors are equivalent to
[`descendants`](@ref) (no undirected edges exist). For [`AbstractPDAG`](@ref)
and [`AbstractAG`](@ref), undirected edges extend the reachable set beyond
strict descendants.

When `open = true` (open definition, default), `node` itself is excluded from
the result. When `open = false` (closed definition), `node` is included. The
default can be changed project-wide via Preferences.jl:
`set_preferences!(CausalStructures, "open" => false)` (restart Julia after).

`node` may also be an `AbstractVector{Symbol}`: the result is then the union over
its members, and `open` excludes or includes every member (with `open = true`,
even a member reached from another member is excluded).

# Arguments
- `cg::Union{DAG,ADMG,AbstractPDAG,AbstractAG}`: the graph to query.
- `node::Union{Symbol,AbstractVector{Symbol}}`: the node(s) whose posteriors to return.

# Keywords
- `open::Bool = true`: whether to exclude `node` from the result.

# Returns
The `Vector{Symbol}` of posteriors.

# Examples

```jldoctest
julia> dag = DAG("A --> B --> C");

julia> posteriors(dag, :A)  # same as descendants for a DAG
2-element Vector{Symbol}:
 :B
 :C

julia> pdag = PDAG("A --> B --- C");

julia> posteriors(pdag, :A)  # B via directed edge, C via undirected edge from B
2-element Vector{Symbol}:
 :B
 :C

julia> posteriors(pdag, :C)  # C reaches B via undirected edge only
1-element Vector{Symbol}:
 :B
```
"""
posteriors(cg::DAG, node::Symbol; open::Bool = _OPEN_DEFAULT) = descendants(cg, node; open)

posteriors(cg::ADMG, node::Symbol; open::Bool = _OPEN_DEFAULT) = descendants(cg, node; open)

function posteriors(
    cg::Union{AbstractPDAG,AbstractAG},
    node::Symbol;
    open::Bool = _OPEN_DEFAULT,
)
    return _directed_undirected_reach(cg, node, _children_slice; open)
end

# Node-set forms: the union of the members' open results. With `open = true`
# every member is excluded, even one reached from another member; with
# `open = false` every member is included.
function _set_reach(f::F, cg::CausalGraph, ns::AbstractVector{Symbol}, open::Bool) where {F}
    B = cg.backend
    keep = falses(length(B.nodes))
    for v in ns
        for u in f(cg, v; open = true)
            keep[node_index(cg, u)] = true
        end
    end
    for v in ns
        keep[node_index(cg, v)] = !open
    end
    return B.nodes[keep]
end

for (f, G) in (
    (:ancestors, :(Union{DAG,AbstractPDAG,ADMG,AbstractAG})),
    (:descendants, :(Union{DAG,AbstractPDAG,ADMG,AbstractAG})),
    (:anteriors, :(Union{DAG,ADMG,AbstractPDAG,AbstractAG})),
    (:posteriors, :(Union{DAG,ADMG,AbstractPDAG,AbstractAG})),
    (:possible_ancestors, :(Union{AbstractPDAG,PAG})),
    (:possible_descendants, :(Union{AbstractPDAG,PAG})),
)
    @eval $f(cg::$G, nodes::AbstractVector{Symbol}; open::Bool = _OPEN_DEFAULT) =
        _set_reach($f, cg, nodes, open)
end

# Marks every node reachable from `node_idx` via a collider path (Pellet &
# Elisseeff 2008): a path of length >= 2 whose interior nodes all have an
# arrowhead pointing into them from both adjacent path edges.
function _collider_reachable!(reached::BitVector, B, node_idx::Int)
    n = length(reached)
    queued = falses(n)
    queue = Int[]

    seed!(v) =
        if !queued[v]
            queued[v] = true
            push!(queue, v)
        end
    for v in _children_slice(B, node_idx)
        seed!(v)
    end
    for v in _spouses_slice(B, node_idx)
        seed!(v)
    end

    while !isempty(queue)
        v = pop!(queue)
        for w in _parents_slice(B, v)
            w == node_idx || (reached[w] = true)
        end
        for w in _spouses_slice(B, v)
            if w != node_idx
                reached[w] = true
                seed!(w)
            end
        end
    end
    return reached
end

# Marks `node_idx`'s parents, children, and co-parents (other parents of its
# children) in `seen`.
function _mark_parents_children_coparents!(seen::BitVector, B, node_idx::Int)
    for parent_idx in _parents_slice(B, node_idx)
        seen[parent_idx] = true
    end
    for child_idx in _children_slice(B, node_idx)
        seen[child_idx] = true
        for parent_idx in _parents_slice(B, child_idx)
            parent_idx != node_idx && (seen[parent_idx] = true)
        end
    end
    return seen
end

"""
    markov_blanket(cg::Union{DAG,AbstractPDAG,ADMG,AbstractAG,PAG}, node::Symbol) -> Vector{Symbol}

Return the Markov blanket of `node` in `cg`. The Markov blanket is the minimal
set of nodes that renders `node` conditionally independent of all other nodes in
the graph.

For a [`DAG`](@ref), the Markov blanket is the set of parents, children, and
co-parents (other parents of `node`'s children). For a [`AbstractPDAG`](@ref),
undirected neighbors are also included. For an [`ADMG`](@ref) or
[`AbstractAG`](@ref), it is parents, children, co-parents, spouses, and (for an
`AbstractAG`) undirected neighbors, plus every node reachable by a collider path
[pelletelisseeff2008finding](@cite): a path of length >= 2 whose interior nodes
are all colliders. For a [`PAG`](@ref), the blanket is computed
on a underlying [`MAG`](@ref).

# Arguments
- `cg::Union{DAG,AbstractPDAG,ADMG,AbstractAG,PAG}`: the graph to query.
- `node::Symbol`: the node whose Markov blanket to return.

# Returns
The `Vector{Symbol}` of nodes in the Markov blanket.

# Examples

```jldoctest
julia> dag = DAG("A --> B --> C, D --> C");

julia> markov_blanket(dag, :B)
3-element Vector{Symbol}:
 :A
 :C
 :D

julia> markov_blanket(dag, :C)
2-element Vector{Symbol}:
 :B
 :D

julia> mag = MAG("A <-> B <-> C");

julia> markov_blanket(mag, :A)
2-element Vector{Symbol}:
 :B
 :C
```

# References

- [pelletelisseeff2008finding](@citet)
"""
function markov_blanket(cg::DAG, node::Symbol)
    B = cg.backend
    node_idx = node_index(cg, node)
    seen = falses(length(B.nodes))

    _mark_parents_children_coparents!(seen, B, node_idx)

    seen[node_idx] = false
    return [B.nodes[i] for i in eachindex(seen) if seen[i]]
end

function markov_blanket(cg::AbstractPDAG, node::Symbol)
    B = cg.backend
    node_idx = node_index(cg, node)
    seen = falses(length(B.nodes))

    _mark_parents_children_coparents!(seen, B, node_idx)
    for nbr_idx in _undirected_slice(B, node_idx)
        seen[nbr_idx] = true
    end

    seen[node_idx] = false
    return [B.nodes[i] for i in eachindex(seen) if seen[i]]
end

function markov_blanket(cg::ADMG, node::Symbol)
    B = cg.backend
    node_idx = node_index(cg, node)
    seen = falses(length(B.nodes))

    _mark_parents_children_coparents!(seen, B, node_idx)
    for spouse_idx in _spouses_slice(B, node_idx)
        seen[spouse_idx] = true
    end
    _collider_reachable!(seen, B, node_idx)

    seen[node_idx] = false
    return [B.nodes[i] for i in eachindex(seen) if seen[i]]
end

function markov_blanket(cg::AbstractAG, node::Symbol)
    B = cg.backend
    node_idx = node_index(cg, node)
    seen = falses(length(B.nodes))

    _mark_parents_children_coparents!(seen, B, node_idx)
    for spouse_idx in _spouses_slice(B, node_idx)
        seen[spouse_idx] = true
    end
    for nbr_idx in _undirected_slice(B, node_idx)
        seen[nbr_idx] = true
    end
    _collider_reachable!(seen, B, node_idx)

    seen[node_idx] = false
    return [B.nodes[i] for i in eachindex(seen) if seen[i]]
end

markov_blanket(cg::PAG, node::Symbol) = markov_blanket(mag_from_pag(cg), node)

"""
    spouses(cg::Union{ADMG,AbstractAG,PAG}, node::Symbol) -> Vector{Symbol}

Return the spouses of `node` in `cg`: nodes connected to `node` via a
bidirected edge (`node <-> spouse`).

# Arguments
- `cg::Union{ADMG,AbstractAG,PAG}`: the graph to query.
- `node::Symbol`: the node whose spouses to return.

# Returns
The `Vector{Symbol}` of spouses.

# Examples

```jldoctest
julia> admg = ADMG("A --> B, A <-> C");

julia> spouses(admg, :A)
1-element Vector{Symbol}:
 :C

julia> spouses(admg, :B)
Symbol[]
```
"""
function spouses(cg::Union{ADMG,AbstractAG,PAG}, node::Symbol)
    B = cg.backend
    idx = node_index(cg, node)
    return B.nodes[_spouses_slice(B, idx)]
end

"""
    districts(cg::Union{ADMG,AbstractAG}) -> Vector{Vector{Symbol}}

Return all districts (c-components) of `cg`.

A district is a maximal set of nodes connected via bidirected edges. Singleton
nodes with no bidirected edges each form their own district.

# Arguments
- `cg::Union{ADMG,AbstractAG}`: the graph to query.

# Returns
The `Vector{Vector{Symbol}}` of districts.

# Examples

```jldoctest
julia> admg = ADMG("A --> B, A <-> C, D <-> E");

julia> districts(admg)
3-element Vector{Vector{Symbol}}:
 [:A, :C]
 [:B]
 [:D, :E]
```
"""
function districts(cg::Union{ADMG,AbstractAG})
    B = cg.backend
    n = length(B.nodes)
    comp = zeros(Int, n)
    cid = 0
    for s = 1:n
        comp[s] != 0 && continue
        cid += 1
        comp[s] = cid
        stack = [s]
        while !isempty(stack)
            u = pop!(stack)
            for w in _spouses_slice(B, u)
                if comp[w] == 0
                    comp[w] = cid
                    push!(stack, w)
                end
            end
        end
    end
    result = [Symbol[] for _ = 1:cid]
    for (i, c) in enumerate(comp)
        push!(result[c], B.nodes[i])
    end
    return result
end
