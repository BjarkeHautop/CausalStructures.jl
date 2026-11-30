# Drawing primitives and the plot recipe.
#
# Each CausalEdge carries src_end / dst_end (Tail | Arrow | Circle), drawn as
# a plain end, an arrowhead, or an open circle - see `_edge_type`.

const _Tail = CausalStructures.Tail
const _Arrow = CausalStructures.Arrow
const _Circle = CausalStructures.Circle

function _norm2(p::Point2f)
    sqrt(p[1]^2 + p[2]^2)
end

_resolve_font(font) =
    font isa Symbol ? Makie.to_font(Makie.theme(:fonts), font) : Makie.to_font(font)

# Angle (radians) to draw an edge label at, following a unit tangent vector
# but flipped upright when it points leftward. Negating
# the vector before taking its angle keeps the result in atan's own (-pi, pi]
# range instead of overflowing to 2pi when the original angle was already pi.
function _upright_angle(tan::Point2f)
    t = tan[1] < 0.0f0 ? -tan : tan
    return atan(t[2], t[1])
end

# Filled circle polygon in data coordinates, for open-circle edge markers.
function _draw_filled_circle!(
    parent,
    center::Point2f,
    radius::Float32;
    color = :white,
    strokecolor = :black,
    strokewidth = 1.5f0,
)
    n = 60
    θ = (2.0f0 * Float32(π) * i / n for i = 0:n)
    pts = [Point2f(center[1] + radius * cos(t), center[2] + radius * sin(t)) for t in θ]
    Makie.poly!(
        parent,
        pts;
        color = color,
        strokecolor = strokecolor,
        strokewidth = strokewidth,
    )
end

# Triangle arrowhead, outlined in `color` and filled with `fill` (which may
# be a transparent/`:transparent` color for a hollow, outline-only arrowhead).
function _draw_arrowhead!(
    parent,
    tip::Point2f,
    dir::Point2f,
    size::Float32;
    color = :black,
    fill = color,
    linewidth = 1.5f0,
)
    perp = Point2f(-dir[2], dir[1])
    base = tip - size * dir
    pts = [tip, base + 0.5f0 * size * perp, base - 0.5f0 * size * perp]
    Makie.poly!(parent, pts; color = fill, strokecolor = color, strokewidth = linewidth)
end

function _edge_path(
    e::CausalEdge,
    g_src::_NodeGeom,
    g_dst::_NodeGeom,
    obstacles::AbstractVector{Tuple{Point2f,Float32}},
    fan_slot::Float32,
    curvature::Union{Float32,Nothing},
    px_per_data_unit::Float32,
    linewidth::Real,
    explicit_path::Union{AbstractVector{Point2f},Nothing} = nothing;
    edge_gap::Real = 0,
)
    p_src, p_dst = g_src.center, g_dst.center
    diff = p_dst - p_src
    len = _norm2(diff)
    len < 1.0f-6 && return nothing

    has_arrow_src = e.src_end === _Arrow
    has_arrow_dst = e.dst_end === _Arrow
    has_circle_src = e.src_end === _Circle
    has_circle_dst = e.dst_end === _Circle

    # Arrowheads and circle marks are stroked outlines, so the stroke paints
    # roughly linewidth/2 (screen pixels) past the path coordinate. Without
    # this gap a tip placed exactly on the node boundary overlaps the node.
    # The user's `edge_gap` (also pixels) is added on top, at both ends. Only
    # the clipping geometry is inflated; routing still sees the true nodes.
    half_lw_data = (Float32(linewidth) / 2.0f0) / px_per_data_unit
    user_gap_data = Float32(edge_gap) / px_per_data_unit
    gap_from = ((has_arrow_src || has_circle_src) ? half_lw_data : 0.0f0) + user_gap_data
    gap_to = ((has_arrow_dst || has_circle_dst) ? half_lw_data : 0.0f0) + user_gap_data
    g_from = _inflate(g_src, gap_from)
    g_to = _inflate(g_dst, gap_to)

    explicit =
        explicit_path === nothing ? nothing : _clip_edge_path(explicit_path, g_from, g_to)
    explicit !== nothing && return explicit

    # Minimum gap (beyond an obstacle's own radius) an edge must keep from a
    # non-incident node before it is left alone.
    clearance = 0.2f0 * (_circumradius(g_src) + _circumradius(g_dst))

    bowed =
        curvature !== nothing ?
        _bowed_edge_path(p_src, p_dst, g_from, g_to, curvature * len) : nothing
    routed =
        bowed === nothing ?
        _route_edge_path(p_src, p_dst, g_from, g_to, obstacles, clearance) : nothing
    fanned =
        bowed === nothing && routed === nothing && fan_slot != 0.0f0 ?
        _bowed_edge_path(p_src, p_dst, g_from, g_to, fan_slot * 0.3f0 * len) : nothing

    if bowed !== nothing
        bowed
    elseif routed !== nothing
        routed
    elseif fanned !== nothing
        fanned
    else
        dir = Point2f(diff[1] / len, diff[2] / len)
        d_from = _boundary_distance(g_from, dir)
        d_to = _boundary_distance(g_to, dir)
        # The gaps leave no room between the nodes (e.g. a large `edge_gap`):
        # skip the edge rather than draw it reversed.
        d_from + d_to >= len && return nothing
        [p_src + d_from * dir, p_dst - d_to * dir]
    end
end

function _draw_edge!(
    parent,
    e::CausalEdge,
    g_src::_NodeGeom,
    g_dst::_NodeGeom,
    r_arrow::Float32,
    r_circle::Float32,
    obstacles::AbstractVector{Tuple{Point2f,Float32}},
    fan_slot::Float32,
    curvature::Union{Float32,Nothing},
    px_per_data_unit::Float32,
    explicit_path::Union{AbstractVector{Point2f},Nothing} = nothing;
    color = :black,
    fill = color,
    linewidth = 1.5f0,
    linestyle = nothing,
    edge_gap = 0,
)
    path = _edge_path(
        e,
        g_src,
        g_dst,
        obstacles,
        fan_slot,
        curvature,
        px_per_data_unit,
        linewidth,
        explicit_path;
        edge_gap = edge_gap,
    )
    path === nothing && return nothing

    has_arrow_src = e.src_end === _Arrow
    has_arrow_dst = e.dst_end === _Arrow
    has_circle_src = e.src_end === _Circle
    has_circle_dst = e.dst_end === _Circle

    m = length(path)
    tan_src = _unit(path[2] - path[1])
    tan_dst = _unit(path[m] - path[m-1])

    # Pull the shaft ends back along the path (by arc length) to leave room
    # for arrowheads.
    trim_start = has_arrow_src ? r_arrow : 0.0f0
    trim_end = has_arrow_dst ? r_arrow : 0.0f0
    shaft = _trim_polyline(path, trim_start, trim_end)
    length(shaft) >= 2 && Makie.lines!(
        parent,
        shaft;
        color = color,
        linewidth = linewidth,
        linestyle = linestyle,
    )

    has_arrow_dst && _draw_arrowhead!(
        parent,
        path[m],
        tan_dst,
        r_arrow;
        color = color,
        fill = fill,
        linewidth = linewidth,
    )
    has_arrow_src && _draw_arrowhead!(
        parent,
        path[1],
        Point2f(-tan_src[1], -tan_src[2]),
        r_arrow;
        color = color,
        fill = fill,
        linewidth = linewidth,
    )

    # Open circles: centered one radius out from `path`'s endpoint (which
    # already sits gap_from/gap_to past the true node boundary - see above)
    # so the inner edge of the circle sits just clear of the node.
    if has_circle_src
        _draw_filled_circle!(
            parent,
            path[1] + r_circle * tan_src,
            r_circle;
            strokecolor = color,
            strokewidth = linewidth,
        )
    end
    if has_circle_dst
        _draw_filled_circle!(
            parent,
            path[m] - r_circle * tan_dst,
            r_circle;
            strokecolor = color,
            strokewidth = linewidth,
        )
    end
    return path
end

# Signed fan-out slot per edge: 0 if it's alone on its node pair, otherwise
# evenly spaced around 0, ignoring direction so antiparallel edges fan out
# too. Since `_bowed_edge_path` bows along each edge's own src->dst vector, a
# reversed edge needs its sign flipped to land opposite its sibling.
function _edge_fan_slots(edges::AbstractVector{CausalEdge})
    groups = Dict{Tuple{Symbol,Symbol},Vector{Int}}()
    for (i, e) in enumerate(edges)
        key = e.src < e.dst ? (e.src, e.dst) : (e.dst, e.src)
        push!(get!(() -> Int[], groups, key), i)
    end

    slots = zeros(Float32, length(edges))
    for (key, idxs) in groups
        k = length(idxs)
        k == 1 && continue
        for (rank, i) in enumerate(idxs)
            raw = Float32(rank - 1) - Float32(k - 1) / 2.0f0
            flip = edges[i].src == key[1] ? 1.0f0 : -1.0f0
            slots[i] = raw * flip
        end
    end
    return slots
end

function _edge_type(e::CausalEdge)
    s, d = e.src_end, e.dst_end
    s === _Tail && d === _Arrow && return :directed
    s === _Tail && d === _Tail && return :undirected
    s === _Arrow && d === _Arrow && return :bidirected
    s === _Circle && d === _Arrow && return :partially_directed
    s === _Circle && d === _Tail && return :partially_undirected
    s === _Circle && d === _Circle && return :partial
    return :unknown
end

# Resolve a per-edge style attribute: a scalar, or a Dict keyed by CausalEdge,
# (src, dst) tuple, edge type, or :default, most specific first.
function _resolve_edge(val, e::CausalEdge, fallback)
    val isa AbstractDict || return val
    haskey(val, e) && return val[e]
    key = (e.src, e.dst)
    haskey(val, key) && return val[key]
    rev = (e.dst, e.src)
    haskey(val, rev) && return val[rev]
    key = _edge_type(e)
    haskey(val, key) && return val[key]
    haskey(val, :default) && return val[:default]
    return fallback
end

# `curvature` resolves like any other per-edge style attribute (see
# `_resolve_edge`), just converted to Float32 once resolved.
function _resolve_curvature(val, e::CausalEdge, fallback)
    resolved = _resolve_edge(val, e, fallback)
    return resolved === nothing ? nothing : Float32(resolved)
end

# Look up an `edge_paths` override for `e` (same precedence as
# `_resolve_edge`), carried through the same unit-extent transform already
# applied to `positions` so it stays aligned with them.
function _resolve_edge_path(edge_paths, e::CausalEdge, cx1, cy1, scale1)
    edge_paths === nothing && return nothing
    raw = _resolve_edge(edge_paths, e, nothing)
    raw === nothing && return nothing
    return Point2f[_apply_unit_extent(Point2f(p[1], p[2]), cx1, cy1, scale1) for p in raw]
end

# A NamedTuple-valued recipe attribute (`layout_kwargs`) arrives here as a
# `Makie.Attributes` wrapping each field in its own Observable, rather than
# the plain NamedTuple that was assigned - unwrap it back to one.
_materialize_kwargs(nt::NamedTuple) = nt
_materialize_kwargs(a::Makie.Attributes) = NamedTuple(k => v[] for (k, v) in pairs(a))

# Resolve a per-node style attribute: either a scalar, or a Dict keyed by
# node name, with :default as a fallback.
function _resolve_node(val, node::Symbol, fallback)
    val isa AbstractDict || return val
    haskey(val, node) && return val[node]
    haskey(val, :default) && return val[:default]
    return fallback
end

# Range check for a resolved numeric style value, e.g.
# `_check_value(r > 0, "node_radius", r, "node :A", "positive")`.
function _check_value(ok::Bool, name, val, target, requirement)
    ok || throw(ArgumentError("$name must be $requirement, got $val for $target."))
    return val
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

Makie.@recipe CausalGraphPlot (graph,) begin
    """Node position layout: `Makie.automatic`, a layout method `Symbol` (see [`layout`](@ref)), or precomputed positions."""
    layout = Makie.automatic
    """Extra keywords forwarded to the chosen layout algorithm."""
    layout_kwargs = (;)
    """Per-node label text; defaults to the node's name."""
    node_labels = nothing
    """Per-node marker shape: `:circle`, `:square`, `:ellipse`, or `:rect`."""
    node_shape = :circle
    """Fixed node radius, overriding automatic label-fit sizing; `nothing` fits the node to its label."""
    node_radius = nothing
    """Padding around a node's label used when sizing the node automatically."""
    node_padding = 10.0
    """Arrowhead size; defaults to a fraction of the typical node radius."""
    arrow_size = nothing
    """Open-circle (`o`) endpoint size; defaults to a fraction of the typical node radius."""
    circle_size = nothing
    """Node fill color."""
    node_color = :white
    """Node outline color."""
    node_strokecolor = :black
    """Node outline width."""
    node_strokewidth = 2.0
    """Node outline line style."""
    node_linestyle = nothing
    """Edge line color; inherits the active theme's `linecolor` by default."""
    edge_color = @inherit linecolor :black
    """Arrowhead fill color; defaults to the edge's own color."""
    arrow_fill = nothing
    """Edge line width."""
    linewidth = 1.5
    """Edge line style."""
    edge_linestyle = nothing
    """Extra space (in pixels) left between each end of an edge and the node border."""
    edge_gap = 0.0
    """Per-edge curvature amount for curved edge routing."""
    curvature = nothing
    """Explicit waypoints overriding an edge's drawn route."""
    edge_paths = nothing
    """Node label text color."""
    node_label_color = :black
    """Node label font size."""
    node_label_fontsize = 14.0
    """Node label font."""
    node_label_font = :regular
    """Per-edge label text."""
    edge_labels = nothing
    """Edge label text color; inherits the active theme's `textcolor` by default."""
    edge_label_color = @inherit textcolor :black
    """Edge label font size."""
    edge_label_fontsize = 12.0
    """Edge label font."""
    edge_label_font = :regular
    """Fractional position of an edge label along its path (0 = source, 1 = destination)."""
    edge_label_shift = 0.5
    """Perpendicular offset (in pixels) of an edge label from its edge; defaults to the label's own font size."""
    edge_label_distance = nothing
    """Edge label rotation angle; defaults to following the edge's local tangent."""
    edge_label_rotation = nothing
end

# `Makie.@recipe` auto-generates a docstring for `causalgraphplot` from the
# attribute docstrings above, and generic one-liners for `CausalGraphPlot`
# and `causalgraphplot!`; overriding all three here keeps their wording and
# Documenter source links under our own control rather than Makie's. The
# generated bindings are deleted first so Base.Docs doesn't warn about
# replacing them.
for name in (:causalgraphplot, :causalgraphplot!, :CausalGraphPlot)
    delete!(Docs.meta(@__MODULE__), Docs.Binding(@__MODULE__, name))
end

"""
    causalgraphplot(cg::CausalGraph; kwargs...) -> CausalGraphPlot
    causalgraphplot!(ax, cg::CausalGraph; kwargs...) -> CausalGraphPlot

Recipe-native aliases for [`Makie.plot`](@ref)/`Makie.plot!` on a
[`CausalGraph`](@ref). See that docstring for composing into an existing
figure and the figure-level keywords (`title`, `fig_size`, ...) that only
`Makie.plot` accepts.

# Arguments
- `cg::CausalGraph`: the graph to plot.

# Keywords
- `kwargs...`: any of the attributes listed below.

# Returns
A `CausalGraphPlot`.

# Attributes

Every node and edge keyword below (styling and labels alike) accepts either a
single value for all nodes/edges or a `Dict` for per-node/per-edge overrides
(`edge_paths` only takes a `Dict`). A node `Dict` is keyed by node name; an
edge `Dict` by a [`CausalEdge`](@ref), a `(src, dst)` tuple (either order), or
an edge-type symbol, checked in that order. Both fall back to a `:default` key.

## Layout

| Keyword         | Default            | Controls                                    |
|:--------------- |:------------------- |:--------------------------------------------- |
| `layout`        | `Makie.automatic`  | node position layout; see [`layout`](@ref)  |
| `layout_kwargs` | `(;)`               | extra keywords forwarded to the layout algorithm |

## Node styling

| Keyword            | Default   | Controls                                             |
|:------------------ |:--------- |:------------------------------------------------------ |
| `node_color`       | `:white` | fill color                                           |
| `node_strokecolor` | `:black` | border color                                         |
| `node_strokewidth` | `2.0`     | border line width, drawn outside the node            |
| `node_linestyle`   | `nothing` | border line style (`nothing` = solid)                |
| `node_shape`       | `:circle`| `:circle`, `:square`, `:ellipse`, or `:rect`         |
| `node_radius`      | `nothing` | fixed node radius, inside the border; `nothing` sizes each node to its label |
| `node_padding`     | `10.0`    | label clearance used when sizing a node automatically |

## Edge styling

| Keyword          | Default   | Controls                                       |
|:---------------- |:--------- |:------------------------------------------------ |
| `edge_color`     | inherits theme's `linecolor` | line/marker color              |
| `arrow_fill`     | `nothing` | arrowhead fill color; `nothing` matches `edge_color` |
| `linewidth`      | `1.5`     | line width                                     |
| `edge_linestyle` | `nothing` | line style (`nothing` = solid)                 |
| `edge_gap`       | `0.0`     | extra space (pixels) between each edge end and the node border |
| `curvature`     | `nothing` | how far an edge bows; also disables automatic routing around other nodes |
| `edge_paths`     | `nothing` | explicit waypoints overriding an edge's drawn route |
| `arrow_size`     | `nothing` | arrowhead size; `nothing` scales with `node_radius`, or with the label font size for text-fit nodes |
| `circle_size`    | `nothing` | open-circle (`o`) endpoint size; `nothing` scales like `arrow_size` |

## Labels

| Keyword                | Default    | Controls                                     |
|:----------------------- |:---------- |:----------------------------------------------- |
| `node_labels`          | `nothing`  | per-node label text; defaults to the node's name |
| `node_label_color`    | `:black`   | node label text color                        |
| `node_label_fontsize`  | `14.0`     | node label font size                         |
| `node_label_font`      | `:regular` | node label font                              |
| `edge_labels`          | `nothing`  | per-edge label text                          |
| `edge_label_color`     | inherits theme's `textcolor` | edge label text color        |
| `edge_label_fontsize`  | `12.0`     | edge label font size                         |
| `edge_label_font`      | `:regular` | edge label font                              |
| `edge_label_shift`     | `0.5`      | position along the edge, 0 (source) to 1 (destination) |
| `edge_label_distance`  | `nothing`  | perpendicular gap from the edge; `nothing` scales with `edge_label_fontsize` |
| `edge_label_rotation`  | `nothing`  | label angle; `nothing` follows the edge's own angle |

See the [Plotting](@ref plotting-guide) page for styling precedence rules,
examples, and runnable code (under [`Makie.plot`](@ref)).
"""
causalgraphplot

"""
    causalgraphplot!(ax, cg::CausalGraph; kwargs...) -> CausalGraphPlot

Mutating variant of [`causalgraphplot`](@ref); draws into an existing `ax`.

# Arguments
- `ax`: the axis to draw into.
- `cg::CausalGraph`: the graph to plot.

# Keywords
- `kwargs...`: any of the attributes documented in [`causalgraphplot`](@ref).

# Returns
A `CausalGraphPlot`.

See [`Makie.plot`](@ref) for runnable examples.
"""
causalgraphplot!

"""
    CausalGraphPlot

The plot type for [`causalgraphplot`](@ref)/[`causalgraphplot!`](@ref), and
the type returned by [`Makie.plot`](@ref)/`Makie.plot!` on a [`CausalGraph`](@ref).
"""
CausalGraphPlot

# The graph's topology (node/edge count, each edge's src_end/dst_end) is
# fixed for this plot's lifetime, so the set of child subplots never changes;
# only their data does. Every redraw clears and recreates them wholesale
# (`empty!(plot.plots)`) rather than diffing a variable subplot structure.
#
# Node/label sizing reads the containing Axis's live pixel viewport, and the
# viewport itself is tracked as an `onany` input below, so a plain window
# resize with no attribute touched still re-solves node/label sizing to fit.
function Makie.plot!(plot::CausalGraphPlot)
    function update_plot(
        cg,
        layout,
        layout_kwargs,
        node_labels,
        node_shape,
        node_radius,
        node_padding,
        arrow_size,
        circle_size,
        node_color,
        node_strokecolor,
        node_strokewidth,
        node_linestyle,
        edge_color,
        arrow_fill,
        linewidth,
        edge_linestyle,
        edge_gap,
        curvature,
        edge_paths,
        node_label_color,
        node_label_fontsize,
        node_label_font,
        edge_labels,
        edge_label_color,
        edge_label_fontsize,
        edge_label_font,
        edge_label_shift,
        edge_label_distance,
        edge_label_rotation,
        viewport,
    )
        empty!(plot.plots)

        # Fallback for a node/edge that a style `Dict` (with no `:default`)
        # doesn't match: what the attribute would have been had no value been
        # passed, i.e. a `CausalGraphPlot` theme entry, else the recipe default
        # (following `@inherit`). If that is itself a `Dict`, the built-in
        # default is used instead.
        scene = Makie.parent_scene(plot)
        fallback = Dict{Symbol,Any}()
        for (name, builtin) in (
            :node_shape => :circle,
            :node_radius => nothing,
            :node_padding => 10.0f0,
            :node_color => :white,
            :node_strokecolor => :black,
            :node_strokewidth => 2.0f0,
            :node_linestyle => nothing,
            :node_label_color => :black,
            :node_label_fontsize => 14.0f0,
            :node_label_font => :regular,
            :edge_color => :black,
            :arrow_fill => nothing,
            :linewidth => 1.5f0,
            :edge_linestyle => nothing,
            :edge_gap => 0.0f0,
            :curvature => nothing,
            :arrow_size => nothing,
            :circle_size => nothing,
            :edge_label_color => :black,
            :edge_label_fontsize => 12.0f0,
            :edge_label_font => :regular,
            :edge_label_shift => 0.5f0,
            :edge_label_distance => nothing,
            :edge_label_rotation => nothing,
        )
            themed = Makie.lookup_default(CausalGraphPlot, scene, name)
            fallback[name] = themed isa AbstractDict ? builtin : themed
        end

        node_names = cg.backend.nodes
        n = length(node_names)
        n == 0 && error("Cannot plot an empty graph (0 nodes).")

        resolved_layout =
            layout === Makie.automatic ? CausalStructures._default_layout_method(cg) :
            layout
        raw_positions, auto_edge_paths = _positions_and_auto_edge_paths(
            cg,
            resolved_layout,
            _materialize_kwargs(layout_kwargs),
        )
        # A user-supplied `edge_paths` only overrides the edges it names;
        # edges with an auto-computed path (e.g. from `layout = :sugiyama`)
        # keep it.
        edge_paths = if edge_paths === nothing
            auto_edge_paths
        elseif auto_edge_paths === nothing
            edge_paths
        else
            _merge_edge_paths(auto_edge_paths, edge_paths)
        end
        cx1, cy1, scale1 = _unit_extent_params(raw_positions)
        positions = Point2f[_apply_unit_extent(p, cx1, cy1, scale1) for p in raw_positions]

        shapes = Symbol[
            Symbol(_resolve_node(node_shape, nd, fallback[:node_shape])) for
            nd in node_names
        ]
        for (i, sh) in enumerate(shapes)
            sh in _NODE_SHAPES || error(
                "Unknown node_shape $(repr(sh)) for node $(repr(node_names[i])). " *
                "Available: " *
                join(map(repr, _NODE_SHAPES), ", ") *
                ".",
            )
        end

        label_texts = [
            node_labels === nothing ? string(nd) :
            _resolve_node(node_labels, nd, string(nd)) for nd in node_names
        ]

        # Text is fixed-pixel-sized regardless of zoom, so node sizes (data
        # units) are solved for the pixels-per-data-unit ratio the Axis's
        # real pixel area implies.
        avail_w, avail_h = Float32.(Makie.widths(viewport))

        xs = [p[1] for p in positions]
        ys = [p[2] for p in positions]
        bbox_w = max(maximum(xs) - minimum(xs), 1.0f-3)
        bbox_h = max(maximum(ys) - minimum(ys), 1.0f-3)

        strokewidths = Float32[
            _resolve_node(node_strokewidth, nd, fallback[:node_strokewidth]) for
            nd in node_names
        ]
        for (nd, w) in zip(node_names, strokewidths)
            _check_value(w >= 0, "node_strokewidth", w, "node $(repr(nd))", "non-negative")
        end

        # A node with a fixed `node_radius` uses it directly; the rest
        # (`nothing`) are sized to fit their label.
        fixed_radii =
            [_resolve_node(node_radius, nd, fallback[:node_radius]) for nd in node_names]
        for (nd, r) in zip(node_names, fixed_radii)
            r === nothing ||
                _check_value(r > 0, "node_radius", r, "node $(repr(nd))", "positive")
        end
        fit_idx = findall(isnothing, fixed_radii)
        half_w = Float32[r === nothing ? 0.0f0 : Float32(r) for r in fixed_radii]
        half_h = copy(half_w)
        # Per-node size that arrowheads/circle markers scale with: a fixed
        # `node_radius` as is, a text-fit node as a one-character circle node
        # at its font size, so long labels don't inflate the markers.
        marker_radii = copy(half_w)
        if !isempty(fit_idx)
            paddings = Dict(
                i =>
                    _resolve_node(node_padding, node_names[i], fallback[:node_padding])
                for i in fit_idx
            )
            for (i, pad) in paddings
                _check_value(
                    pad >= 0,
                    "node_padding",
                    pad,
                    "node $(repr(node_names[i]))",
                    "non-negative",
                )
            end
            pixel_sizes = Dict(
                i => max.(
                    6.0f0,
                    _text_fit_pixel_size(
                        label_texts[i],
                        shapes[i],
                        _resolve_node(
                            node_label_fontsize,
                            node_names[i],
                            fallback[:node_label_fontsize],
                        ),
                        _resolve_node(
                            node_label_font,
                            node_names[i],
                            fallback[:node_label_font],
                        ),
                        paddings[i],
                    ),
                ) for i in fit_idx
            )
            # Nodes are kept apart by their circumradius, whatever their shape.
            pixel_radii = Float32[
                _circumradius(
                    _NodeGeom(
                        Point2f(0, 0),
                        shapes[i],
                        pixel_sizes[i][1],
                        pixel_sizes[i][2],
                    ),
                ) for i in fit_idx
            ]
            # px_per_unit that fits the bbox (plus a margin sized to the
            # largest label, in data units at that same ratio) inside the
            # available area. Solved in closed form:
            # margin = 1.3*maxpr/px, so
            # px*bbox + 2*1.3*maxpr = avail  =>  px = (avail - 2.6*maxpr)/bbox.
            maxpr = maximum(pixel_radii)
            px_fit_w = (avail_w - 2.6f0 * maxpr) / bbox_w
            px_fit_h = (avail_h - 2.6f0 * maxpr) / bbox_h
            px_per_unit = max(10.0f0, min(px_fit_w, px_fit_h))
            for i in fit_idx
                half_w[i] = pixel_sizes[i][1] / px_per_unit
                half_h[i] = pixel_sizes[i][2] / px_per_unit
                ref_px, _ = _text_fit_pixel_size(
                    "X",
                    :circle,
                    _resolve_node(
                        node_label_fontsize,
                        node_names[i],
                        fallback[:node_label_fontsize],
                    ),
                    _resolve_node(
                        node_label_font,
                        node_names[i],
                        fallback[:node_label_font],
                    ),
                    paddings[i],
                )
                marker_radii[i] = max(6.0f0, ref_px) / px_per_unit
            end
        end

        geoms = [
            _NodeGeom(positions[i], shapes[i], half_w[i], half_h[i]) for
            i in eachindex(positions)
        ]
        radii = Float32[_circumradius(g) for g in geoms]

        r_typical = Float32(sum(marker_radii) / n)
        default_r_arrow = r_typical * 0.4f0
        default_r_circle = r_typical * 0.28f0

        node_idx = Dict{Symbol,Int}(node_names[i] => i for i in eachindex(node_names))
        fan_slots = _edge_fan_slots(cg.edges)

        # Only feeds the arrowhead/circle-marker clearance gap in `_edge_path`
        # below - the Axis auto-scales its own data limits from the actual
        # geometry drawn here, so this doesn't need to match that exactly.
        margin = 1.3f0 * maximum(radii)
        px_per_data_unit =
            min(avail_w / (bbox_w + 2.0f0 * margin), avail_h / (bbox_h + 2.0f0 * margin))

        # A node's size (`geoms`) is the space inside its border: Makie strokes
        # a border centered on the outline it is given, so the outline is
        # drawn half a stroke (pixels) further out (`drawn`), and the border's
        # outer edge lies a whole stroke out (`outer`). Edges stop, and route
        # around other nodes, at that outer edge.
        to_data(w) = w / px_per_data_unit
        drawn =
            [_inflate(geoms[i], to_data(strokewidths[i] / 2.0f0)) for i in eachindex(geoms)]
        outer = [_inflate(geoms[i], to_data(strokewidths[i])) for i in eachindex(geoms)]

        # Edges drawn first so nodes appear on top.
        for (i, e) in enumerate(cg.edges)
            src_idx = node_idx[e.src]
            dst_idx = node_idx[e.dst]
            obstacles = Tuple{Point2f,Float32}[
                (positions[j], _circumradius(outer[j])) for
                j in eachindex(positions) if j != src_idx && j != dst_idx
            ]

            resolved_gap = _resolve_edge(edge_gap, e, fallback[:edge_gap])
            _check_value(
                resolved_gap >= 0,
                "edge_gap",
                resolved_gap,
                "edge $(e)",
                "non-negative",
            )
            resolved_arrow_size = _resolve_edge(arrow_size, e, fallback[:arrow_size])
            resolved_arrow_size === nothing || _check_value(
                resolved_arrow_size >= 0,
                "arrow_size",
                resolved_arrow_size,
                "edge $(e)",
                "non-negative",
            )
            resolved_circle_size = _resolve_edge(circle_size, e, fallback[:circle_size])
            resolved_circle_size === nothing || _check_value(
                resolved_circle_size >= 0,
                "circle_size",
                resolved_circle_size,
                "edge $(e)",
                "non-negative",
            )
            resolved_linewidth = _resolve_edge(linewidth, e, fallback[:linewidth])
            _check_value(
                resolved_linewidth >= 0,
                "linewidth",
                resolved_linewidth,
                "edge $(e)",
                "non-negative",
            )

            r_arrow = Float32(something(resolved_arrow_size, default_r_arrow))
            r_circle = Float32(something(resolved_circle_size, default_r_circle))

            resolved_color = _resolve_edge(edge_color, e, fallback[:edge_color])
            path = _draw_edge!(
                plot,
                e,
                outer[src_idx],
                outer[dst_idx],
                r_arrow,
                r_circle,
                obstacles,
                fan_slots[i],
                _resolve_curvature(curvature, e, fallback[:curvature]),
                px_per_data_unit,
                _resolve_edge_path(edge_paths, e, cx1, cy1, scale1);
                color = resolved_color,
                fill = something(
                    _resolve_edge(arrow_fill, e, fallback[:arrow_fill]),
                    resolved_color,
                ),
                linewidth = Float32(resolved_linewidth),
                linestyle = _resolve_edge(edge_linestyle, e, fallback[:edge_linestyle]),
                edge_gap = resolved_gap,
            )

            if edge_labels !== nothing && path !== nothing
                text = _resolve_edge(edge_labels, e, nothing)
                if text !== nothing
                    resolved_edge_label_fontsize = Float32(
                        _resolve_edge(
                            edge_label_fontsize,
                            e,
                            fallback[:edge_label_fontsize],
                        ),
                    )
                    shift = Float32(
                        _resolve_edge(edge_label_shift, e, fallback[:edge_label_shift]),
                    )
                    _check_value(
                        0 <= shift <= 1,
                        "edge_label_shift",
                        shift,
                        "edge $(e)",
                        "between 0 and 1",
                    )
                    mid = _path_point_at_fraction(path, shift)
                    # Offset perpendicular to the path's local tangent (taken
                    # near `shift`, not always the midpoint) so the label
                    # clears the line whatever the edge's angle, including
                    # vertical.
                    tan = _unit(
                        _path_point_at_fraction(path, clamp(shift + 0.02f0, 0.0f0, 1.0f0)) - _path_point_at_fraction(
                            path,
                            clamp(shift - 0.02f0, 0.0f0, 1.0f0),
                        ),
                    )
                    perp = Point2f(-tan[2], tan[1])
                    # Scaled to the label's own fontsize by default, so it
                    # clears the line's stroke by roughly a full line height,
                    # whatever the font size; `edge_label_distance` overrides it.
                    resolved_distance = _resolve_edge(
                        edge_label_distance,
                        e,
                        fallback[:edge_label_distance],
                    )
                    gap_px =
                        resolved_distance === nothing ? resolved_edge_label_fontsize :
                        Float32(resolved_distance)
                    pos = mid + (gap_px / px_per_data_unit) * perp
                    resolved_rotation = _resolve_edge(
                        edge_label_rotation,
                        e,
                        fallback[:edge_label_rotation],
                    )
                    Makie.text!(
                        plot,
                        pos[1],
                        pos[2];
                        text = string(text),
                        align = (:center, :center),
                        rotation = resolved_rotation === nothing ? _upright_angle(tan) :
                                   Float32(resolved_rotation),
                        color = _resolve_edge(
                            edge_label_color,
                            e,
                            fallback[:edge_label_color],
                        ),
                        fontsize = resolved_edge_label_fontsize,
                        font = _resolve_edge(
                            edge_label_font,
                            e,
                            fallback[:edge_label_font],
                        ),
                    )
                end
            end
        end

        for i in eachindex(node_names)
            nd = node_names[i]
            _draw_node!(
                plot,
                drawn[i];
                color = _resolve_node(node_color, nd, fallback[:node_color]),
                strokecolor = _resolve_node(
                    node_strokecolor,
                    nd,
                    fallback[:node_strokecolor],
                ),
                strokewidth = strokewidths[i],
                linestyle = _resolve_node(node_linestyle, nd, fallback[:node_linestyle]),
            )
            Makie.text!(
                plot,
                positions[i][1],
                positions[i][2];
                text = label_texts[i],
                align = (:center, :center),
                color = _resolve_node(node_label_color, nd, fallback[:node_label_color]),
                fontsize = Float32(
                    _resolve_node(node_label_fontsize, nd, fallback[:node_label_fontsize]),
                ),
                font = _resolve_node(node_label_font, nd, fallback[:node_label_font]),
            )
        end

        # Invisible, but counted by the Axis's autolimits, which see only the
        # drawn outlines and not the border painted outside them. Added last,
        # so the other plots keep their order.
        Makie.poly!(
            plot,
            [_shape_polygon(g) for g in outer];
            color = :transparent,
            strokewidth = 0,
            inspectable = false,
        )
        return
    end

    # Tracking the Axis's own pixel viewport (not just `plot`'s attributes)
    # as an `onany` input is what makes node/label sizing keep up with a live
    # window resize.
    viewport = Makie.viewport(parent(plot))
    Makie.onany(
        update_plot,
        plot,
        plot.graph,
        plot.layout,
        plot.layout_kwargs,
        plot.node_labels,
        plot.node_shape,
        plot.node_radius,
        plot.node_padding,
        plot.arrow_size,
        plot.circle_size,
        plot.node_color,
        plot.node_strokecolor,
        plot.node_strokewidth,
        plot.node_linestyle,
        plot.edge_color,
        plot.arrow_fill,
        plot.linewidth,
        plot.edge_linestyle,
        plot.edge_gap,
        plot.curvature,
        plot.edge_paths,
        plot.node_label_color,
        plot.node_label_fontsize,
        plot.node_label_font,
        plot.edge_labels,
        plot.edge_label_color,
        plot.edge_label_fontsize,
        plot.edge_label_font,
        plot.edge_label_shift,
        plot.edge_label_distance,
        plot.edge_label_rotation,
        viewport;
        update = true,
    )
    return plot
end

Makie.plottype(::CausalGraph) = CausalGraphPlot

"""
    Makie.plot(cg; kwargs...) -> FigureAxisPlot
    Makie.plot!(ax, cg; kwargs...) -> CausalGraphPlot

Visualize a [`CausalGraph`](@ref) using Makie. Requires loading a Makie
backend (e.g. CairoMakie) before calling.

Every keyword below (except the figure-level ones noted last) is one of its
reactive attributes, so e.g. `plt.node_color[] = :red` restyles the existing
plot in place.

See [`causalgraphplot`](@ref) for the full list of attributes, all of which
are shared by both `plot` and `plot!`. Style keywords accept either a scalar
(applied to everything) or a `Dict` for per-node/per-edge overrides; a
per-edge `Dict` may be keyed by a `CausalEdge`, a `(src, dst)` tuple, an
edge-type symbol, or `:default`. `layout_kwargs` is a `NamedTuple` of extra
keywords forwarded to the chosen layout algorithm, e.g.
`layout_kwargs = (; seed = 1)`.

`title`, `title_fontsize`, `title_color`, `title_gap`, `outer_margin`,
`fig_size`, `stretch_to_fig_size` only apply to `Makie.plot`.

For a project-wide default, use a Makie theme, e.g.
`Makie.set_theme!(CausalGraphPlot = (; node_color = :lightblue))`. `edge_color`
and `edge_label_color` also inherit the active theme's `linecolor`/`textcolor`.

`edge_paths` can be used to override an edge's drawn route directly: a
`Dict` (same keying as other per-edge overrides) from an edge to a vector
of waypoints running from its source node's position to its destination
node's position, in the same coordinates as `layout`.

See the [Plotting](@ref plotting-guide) page for the full keyword reference,
styling precedence rules, and examples.

# Arguments
- `ax`: the axis to draw into; `Makie.plot!` only.
- `cg::CausalGraph`: the graph to plot.

# Keywords
- `layout::Union{Symbol,AbstractVector,AbstractDict,Makie.Automatic} = Makie.automatic`:
  node position layout; see [`layout`](@ref).
- `layout_kwargs::NamedTuple = (;)`: extra keywords forwarded to the layout algorithm.
- `edge_paths::Union{AbstractDict,Nothing} = nothing`: explicit waypoints overriding
  an edge's drawn route.
- `title::Union{AbstractString,Nothing} = nothing`: figure title; `Makie.plot` only.
- `title_fontsize::Union{Real,Nothing} = nothing`: figure title font size; `Makie.plot` only.
- `title_color = nothing`: figure title color; `Makie.plot` only.
- `title_gap::Real = 4.0`: gap between the title and the plot; `Makie.plot` only.
- `outer_margin::Real = 16`: outer margin around the figure, in pixels; `Makie.plot` only.
- `fig_size::NTuple{2,Real} = (600.0, 450.0)`: figure size in pixels; `Makie.plot` only.
- `stretch_to_fig_size::Bool = false`: stretch the plot to fill `fig_size`; `Makie.plot` only.
- `kwargs...`: any other reactive attribute; see [`causalgraphplot`](@ref) for the full list.

# Returns
A `FigureAxisPlot` (for `Makie.plot`) or a `CausalGraphPlot` (for `Makie.plot!`).

# Examples

```jldoctest
julia> using CairoMakie

julia> dag = DAG("A --> B");

julia> fig = Makie.plot(dag);

julia> typeof(fig)
Makie.FigureAxisPlot
```

```julia
using CairoMakie

dag = DAG("A ---> X, A ---> Y, X ---> Y")

Makie.plot(dag; node_color = :lightblue, edge_color = :gray40)
Makie.plot(dag; edge_color = Dict((:A, :X) => :red, :default => :black))
Makie.plot(dag; edge_color = Dict(directed(:A, :X) => :red, :default => :black))
Makie.plot(dag; node_shape = Dict(:A => :square, :default => :circle))
Makie.plot(dag; node_shape = :rect, node_labels = Dict(:A => "Age at\\nbaseline"))
Makie.plot(dag; curvature = Dict((:A, :Y) => 0.3))
Makie.plot(dag; title = "My DAG", layout = :spring, layout_kwargs = (; seed = 1))

# Compose two graphs into one figure:
fig = Figure()
Makie.plot!(Axis(fig[1, 1]; aspect = DataAspect()), dag)
Makie.plot!(Axis(fig[1, 2]; aspect = DataAspect()), dag; node_color = :salmon)
Makie.hidedecorations!.(fig.content)
Makie.hidespines!.(fig.content)
```
"""
function Makie.plot(
    cg::CausalGraph;
    layout::Union{Symbol,AbstractVector,AbstractDict,Makie.Automatic} = Makie.automatic,
    layout_kwargs::NamedTuple = (;),
    edge_paths::Union{AbstractDict,Nothing} = nothing,
    title::Union{AbstractString,Nothing} = nothing,
    title_fontsize::Union{Real,Nothing} = nothing,
    title_color = nothing,
    title_gap::Real = 4.0,
    outer_margin::Real = 16,
    fig_size::NTuple{2,Real} = (600.0, 450.0),
    stretch_to_fig_size::Bool = false,
    kwargs...,
)
    isempty(cg.backend.nodes) && error("Cannot plot an empty graph (0 nodes).")

    if stretch_to_fig_size
        # Precompute final, stretched positions and hand them to the recipe
        # as explicit positions, rather than letting `plot!` invoke the
        # (possibly randomized) layout algorithm a second time.
        resolved_layout =
            layout === Makie.automatic ? CausalStructures._default_layout_method(cg) :
            layout
        raw_positions, auto_edge_paths =
            _positions_and_auto_edge_paths(cg, resolved_layout, layout_kwargs)
        cx1, cy1, scale1 = _unit_extent_params(raw_positions)
        positions = Point2f[_apply_unit_extent(p, cx1, cy1, scale1) for p in raw_positions]

        fig_height_budget = Float32(fig_size[2]) - (title !== nothing ? 40.0f0 : 0.0f0)
        avail_w = Float32(fig_size[1]) - 2.0f0 * Float32(outer_margin)
        avail_h = fig_height_budget - 2.0f0 * Float32(outer_margin)
        stretch_params = _aspect_stretch_params(positions, avail_w / avail_h)
        positions = Point2f[_apply_aspect_stretch(p, stretch_params...) for p in positions]

        # Both auto-computed and user-supplied waypoints are in the layout's
        # own coordinates, so they get the same transform as the positions.
        stretch_paths(paths) = Dict(
            key => Point2f[
                _apply_aspect_stretch(
                    _apply_unit_extent(Point2f(p[1], p[2]), cx1, cy1, scale1),
                    stretch_params...,
                ) for p in path
            ] for (key, path) in paths
        )
        user_edge_paths = edge_paths === nothing ? nothing : stretch_paths(edge_paths)
        edge_paths = if auto_edge_paths === nothing
            user_edge_paths
        elseif user_edge_paths === nothing
            stretch_paths(auto_edge_paths)
        else
            _merge_edge_paths(stretch_paths(auto_edge_paths), user_edge_paths)
        end

        layout = Dict{Symbol,NTuple{2,Float64}}(
            nd => (Float64(p[1]), Float64(p[2])) for
            (nd, p) in zip(cg.backend.nodes, positions)
        )
    end

    fig = Makie.Figure(;
        size = (round(Int, fig_size[1]), round(Int, fig_size[2])),
        figure_padding = outer_margin,
    )
    ax = if title === nothing
        Makie.Axis(fig[1, 1]; aspect = Makie.DataAspect())
    else
        title_kwargs = Dict{Symbol,Any}(:titlegap => Float32(title_gap))
        title_fontsize !== nothing &&
            (title_kwargs[:titlesize] = Float32(title_fontsize))
        title_color !== nothing && (title_kwargs[:titlecolor] = title_color)
        Makie.Axis(fig[1, 1]; aspect = Makie.DataAspect(), title = title, title_kwargs...)
    end
    Makie.hidedecorations!(ax)
    Makie.hidespines!(ax)

    plt = Makie.plot!(ax, cg; layout, layout_kwargs, edge_paths, kwargs...)
    return Makie.FigureAxisPlot(fig, ax, plt)
end
