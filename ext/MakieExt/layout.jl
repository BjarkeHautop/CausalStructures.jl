# Node positions and edge waypoints, in the layout's own (data) coordinates.

# Convert layout output to the Point2f positions used by the drawing
# primitives.
function _positions(cg::CausalGraph, method::Symbol, kwargs)
    return _positions(cg, CausalStructures.layout(cg, method; kwargs...), nothing)
end

function _positions_and_auto_edge_paths(cg::CausalGraph, method::Symbol, kwargs)
    result = CausalStructures._layout_edge_paths_impl(cg, Val(method); kwargs...)
    result === nothing && return _positions(cg, method, kwargs), nothing
    coords, edge_paths = result
    positions = Dict{Symbol,NTuple{2,Float64}}(
        nd => (Float64(p[1]), Float64(p[2])) for (nd, p) in zip(cg.backend.nodes, coords)
    )
    return _positions(cg, positions, nothing), edge_paths
end

_positions_and_auto_edge_paths(cg::CausalGraph, positions, ::Any) =
    (_positions(cg, positions, nothing), nothing)

# Accept a pre-computed positions vector (e.g. from layout() after manual tweaks).
function _positions(cg::CausalGraph, positions::AbstractVector, ::Any)
    n = length(cg.backend.nodes)
    length(positions) == n ||
        error("positions length ($(length(positions))) must match node count ($n)")
    return [Point2f(p[1], p[2]) for p in positions]
end

# Accept positions keyed by node name, rather than in `nodes(cg)` order.
function _positions(cg::CausalGraph, positions::AbstractDict, ::Any)
    out = Vector{Point2f}(undef, length(cg.backend.nodes))
    for (i, nd) in enumerate(cg.backend.nodes)
        haskey(positions, nd) ||
            error("`layout` Dict is missing a position for node $(repr(nd)).")
        p = positions[nd]
        out[i] = Point2f(p[1], p[2])
    end
    return out
end

# Merge user `edge_paths` over auto-computed ones (keyed by `(src, dst)`
# tuples). A user tuple key names an unordered pair, so it also replaces an
# auto path stored under the reversed tuple.
function _merge_edge_paths(auto, user)
    merged = Dict{Any,Any}(auto)
    for key in keys(user)
        key isa Tuple{Symbol,Symbol} && delete!(merged, reverse(key))
    end
    return merge(merged, user)
end

# Node positions, and each edge's waypoints (`nothing` when it has none),
# from the `layout`, `layout_kwargs`, and `edge_paths` attributes. Waypoints
# come from `edge_paths` (keyed like any per-edge style) or from a layout
# that routes edges itself, such as `:sugiyama`; a user path overrides the
# layout's for the edges it names.
function _layout_positions(cg::CausalGraph, layout, layout_kwargs, edge_paths)
    method =
        layout === Makie.automatic ? CausalStructures._default_layout_method(cg) : layout
    positions, auto_paths = _positions_and_auto_edge_paths(cg, method, layout_kwargs)
    paths = if edge_paths === nothing
        auto_paths
    elseif auto_paths === nothing
        edge_paths
    else
        _merge_edge_paths(auto_paths, edge_paths)
    end
    # One element type whatever the paths, as the recipe's compute node needs.
    waypoints = Union{Nothing,Vector{Point2f}}[
        _waypoints(paths === nothing ? nothing : _resolve_edge(paths, e, nothing)) for
        e in cg.edges
    ]
    return positions, waypoints
end

_waypoints(::Nothing) = nothing
_waypoints(raw) = Point2f[Point2f(p[1], p[2]) for p in raw]
