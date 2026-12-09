# Outer constructors for CausalGraph

function build_graph(
    ::Type{T},
    nodes::Set{Symbol},
    edges::Vector{CausalEdge},
) where {T<:CausalGraph}
    return T(nodes, edges)
end

for T in (:DAG, :UG, :PDAG, :CPDAG, :MPDAG, :ADMG, :AG, :MAG, :UNKNOWN, :PAG)
    # `Vararg{Any,N}` forces specialization on the argument count; with a plain
    # `items...` Julia would not specialize when `items` is only passed on.
    @eval function $T(items::Vararg{Any,N}) where {N}
        nodes, edges = _cgraph_collect(items)
        return build_graph($T, nodes, edges)
    end
    # Without this, a single isolated node followed by an edge vector would be
    # taken for the `T(nodes, edges)` constructor's node collection.
    @eval $T(item::Union{GraphNode,Symbol}, edges::Vector{CausalEdge}) =
        build_graph($T, _cgraph_collect((item, edges))...)
end

# `items` is iterated as given (a tuple of constructor arguments or a parsed vector)
# rather than `collect`ed: collecting a mixed tuple such as `(edge, node)` gives a
# `Vector{Any}`, whose items cannot be dispatched on under `--trim=safe`.
function _cgraph_collect(items::Union{Tuple,AbstractVector})
    nodes = Set{Symbol}()
    edges = CausalEdge[]
    for item in items
        _cgraph_push!(nodes, edges, item)
    end
    return nodes, edges
end

function _cgraph_push!(nodes::Set{Symbol}, edges::Vector{CausalEdge}, item::CausalEdge)
    push!(edges, item)
    push!(nodes, item.src)
    push!(nodes, item.dst)
    return nothing
end

_cgraph_push!(nodes::Set{Symbol}, ::Vector{CausalEdge}, item::GraphNode) =
    (push!(nodes, item.name); nothing)

_cgraph_push!(nodes::Set{Symbol}, ::Vector{CausalEdge}, item::Symbol) =
    (push!(nodes, item); nothing)

function _cgraph_push!(
    nodes::Set{Symbol},
    edges::Vector{CausalEdge},
    item::AbstractVector{<:CausalEdge},
)
    for e in item
        _cgraph_push!(nodes, edges, e)
    end
    return nothing
end

_cgraph_push!(
    ::Set{Symbol},
    ::Vector{CausalEdge},
    item::Union{RequiredEdge,ForbiddenEdge},
) = throw(
    ArgumentError(
        "$(typeof(item)) is background knowledge, not a graph edge; " *
        "pass it to BackgroundKnowledge instead",
    ),
)

_cgraph_push!(::Set{Symbol}, ::Vector{CausalEdge}, item) =
    throw(ArgumentError("Unsupported graph item: $(typeof(item))"))
