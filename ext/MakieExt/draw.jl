# The plot recipe and its drawing.
#
# Node positions come from the layout, in data space. Everything else - node
# sizes, labels, border and line widths, arrowheads, edge routing and clipping -
# is worked out in pixel space, from the positions projected through the
# Axis's camera, and drawn with `space = :pixel`. So nodes keep their size and
# shape whatever the Axis's limits, aspect, or zoom, and every size attribute
# is in pixels.
#
# Each CausalEdge carries src_end / dst_end (Tail | Arrow | Circle), drawn as
# a plain end, an arrowhead, or an open circle - see `_edge_type`.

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

# One child plot to draw, in pixel space: its kind (`:poly`, `:lines`, or
# `:text`), its positional argument, and its attributes.
struct _Prim
    kind::Symbol
    arg::Any
    attrs::NamedTuple
end

# The shape an edge end is clipped to: the node `g` (its border's outer edge),
# inflated so the end's mark clears it. Arrowheads and circle marks are
# stroked outlines, so the stroke paints linewidth/2 past the path coordinate;
# without this gap a tip placed exactly on the node boundary overlaps the
# node. The user's `edge_gap` is added on top, at both ends. Only the
# clipping geometry is inflated; routing still sees the true nodes.
function _clip_geom(g::_NodeGeom, mark, linewidth::Real, edge_gap::Real)
    has_mark = mark === _Arrow || mark === _Circle
    return _inflate(g, (has_mark ? Float32(linewidth) / 2.0f0 : 0.0f0) + Float32(edge_gap))
end

function _edge_path(
    e::CausalEdge,
    g_src::_NodeGeom,
    g_dst::_NodeGeom,
    obstacles::AbstractVector{Tuple{Point2f,Float32}},
    fan_slot::Float32,
    curvature::Union{Float32,Nothing},
    linewidth::Real,
    explicit_path::Union{AbstractVector{Point2f},Nothing} = nothing;
    edge_gap::Real = 0,
)
    p_src, p_dst = g_src.center, g_dst.center
    diff = p_dst - p_src
    len = _norm2(diff)
    len < 1.0f-6 && return nothing

    g_from = _clip_geom(g_src, e.src_end, linewidth, edge_gap)
    g_to = _clip_geom(g_dst, e.dst_end, linewidth, edge_gap)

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
        _bowed_edge_path(p_src, p_dst, g_from, g_to, _fan_offset(fan_slot, len)) : nothing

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

# How far an edge sharing its node pair is bowed, for its fan-out slot.
_fan_offset(fan_slot::Float32, len::Float32) = fan_slot * 0.3f0 * len

function _arrowhead_points(tip::Point2f, dir::Point2f, size::Float32)
    perp = Point2f(-dir[2], dir[1])
    base = tip - size * dir
    return [tip, base + 0.5f0 * size * perp, base - 0.5f0 * size * perp]
end

function _circle_points(center::Point2f, radius::Float32; n::Int = 60)
    return [
        Point2f(
            center[1] + radius * cos(2.0f0 * Float32(π) * i / n),
            center[2] + radius * sin(2.0f0 * Float32(π) * i / n),
        ) for i = 0:n
    ]
end

# The center of an open circle of radius `r` marking an edge end that leaves
# the clipping shape `g` at `tip` (on its boundary) in direction `dir`: the
# nearest point along `dir` whose circle clears `g`. Head-on into a circle
# node that is `r` past the tip, but where the edge meets a flat side at a
# slant, or ends near a corner, the circle has to sit further out.
function _circle_center(g::_NodeGeom, tip::Point2f, dir::Point2f, r::Float32)
    clears(t) = _shape_distance(g, tip + t * dir) >= r
    # The distance to the convex shape only grows along `dir` and is at most
    # t, so the answer is in [r, hi]: double `hi` until it clears, capped for
    # an edge that runs nearly along the boundary.
    lo, hi = 0.0f0, r
    while !clears(hi) && hi < 16.0f0 * r
        lo, hi = hi, 2.0f0 * hi
    end
    for _ = 1:20
        mid = (lo + hi) / 2.0f0
        clears(mid) ? (hi = mid) : (lo = mid)
    end
    return tip + hi * dir
end

# The shaft, arrowheads, and open circles of one edge along its clipped
# `path`, whose ends lie on the clipping shapes `g_src` and `g_dst` (see
# `_clip_geom`).
function _push_edge!(
    prims,
    e::CausalEdge,
    path,
    g_src::_NodeGeom,
    g_dst::_NodeGeom,
    r_arrow::Float32,
    r_circle::Float32,
    s,
)
    m = length(path)
    tan_src = _unit(path[2] - path[1])
    tan_dst = _unit(path[m] - path[m-1])

    # Open circles: placed along the edge just clear of the clipping shape
    # (which already sits past the true node boundary - see `_clip_geom`).
    c_src =
        e.src_end === _Circle ? _circle_center(g_src, path[1], tan_src, r_circle) : nothing
    c_dst =
        e.dst_end === _Circle ? _circle_center(g_dst, path[m], -tan_dst, r_circle) : nothing

    # The shaft runs between the marks: pulled back along the path (by arc
    # length) to an arrowhead's base, or to a circle's far side, so none of
    # it shows between a mark and its node.
    trim_start =
        c_src !== nothing ? _norm2(c_src - path[1]) + r_circle :
        e.src_end === _Arrow ? r_arrow : 0.0f0
    trim_end =
        c_dst !== nothing ? _norm2(c_dst - path[m]) + r_circle :
        e.dst_end === _Arrow ? r_arrow : 0.0f0
    shaft = _trim_polyline(path, trim_start, trim_end)
    linestyle = _fit_dashes(s.linestyle, shaft, s.linewidth)
    length(shaft) >= 2 && push!(
        prims,
        _Prim(:lines, shaft, (; color = s.color, linewidth = s.linewidth, linestyle)),
    )

    marker = (; color = s.fill, strokecolor = s.color, strokewidth = s.linewidth)
    e.dst_end === _Arrow &&
        push!(prims, _Prim(:poly, _arrowhead_points(path[m], tan_dst, r_arrow), marker))
    e.src_end === _Arrow &&
        push!(prims, _Prim(:poly, _arrowhead_points(path[1], -tan_src, r_arrow), marker))

    circle = (; color = :white, strokecolor = s.color, strokewidth = s.linewidth)
    c_src === nothing || push!(prims, _Prim(:poly, _circle_points(c_src, r_circle), circle))
    c_dst === nothing || push!(prims, _Prim(:poly, _circle_points(c_dst, r_circle), circle))
    return prims
end

# `linestyle` with its dash pattern stretched or squeezed so the polyline
# `pts` starts and ends on a whole dash, rather than ending on a gap or a
# dash cut short. A solid line (`nothing` or an empty pattern) passes through.
function _fit_dashes(linestyle, pts::AbstractVector{Point2f}, linewidth::Float32)
    linestyle === nothing && return nothing
    style = Makie.convert_attribute(linestyle, Makie.key"linestyle"())
    style isa Makie.Linestyle || return linestyle
    # Cumulative dash/gap boundaries from 0, in line widths: the first dash is
    # [v[1], v[2]], and one period is v[end].
    v = style.value
    (length(v) >= 3 && linewidth > 0) || return linestyle
    dash, period = v[2] - v[1], v[end] - v[1]
    len = sum(_norm2(pts[i+1] - pts[i]) for i = 1:(length(pts)-1); init = 0.0f0) / linewidth
    (dash > 0 && period > 0 && len > 0) || return linestyle
    # Whole periods, then one closing dash. At least one period, so a short
    # edge is squeezed to dash-gap-dash rather than drawn as one solid dash.
    n = max(round((len - dash) / period), 1.0f0)
    scale = len / (n * period + dash)
    return Makie.Linestyle(Float32[(x - v[1]) * scale for x in v])
end

function _push_edge_label!(prims, path, s)
    s.label === nothing && return prims
    mid = _path_point_at_fraction(path, s.label_shift)
    # Offset perpendicular to the path's local tangent (taken near the label,
    # not always the midpoint) so the label clears the line whatever the
    # edge's angle, including vertical.
    tan = _unit(
        _path_point_at_fraction(path, clamp(s.label_shift + 0.02f0, 0.0f0, 1.0f0)) -
        _path_point_at_fraction(path, clamp(s.label_shift - 0.02f0, 0.0f0, 1.0f0)),
    )
    perp = Point2f(-tan[2], tan[1])
    # Scaled to the label's own font size by default, so it clears the line by
    # roughly a full line height whatever the font size.
    distance = something(s.label_distance, s.label_fontsize)
    rotation = something(s.label_rotation, _upright_angle(tan))
    attrs = (;
        text = s.label,
        align = (:center, :center),
        rotation = Float32(rotation),
        color = s.label_color,
        fontsize = s.label_fontsize,
        font = s.label_font,
    )
    return push!(prims, _Prim(:text, mid + distance * perp, attrs))
end

# A node's outline and fill, then its label. `g` is the drawn outline, half a
# border's width outside the node: Makie strokes a border centered on its
# outline.
function _push_node!(prims, g::_NodeGeom, s)
    pts = _shape_polygon(g)
    if s.linestyle === nothing
        attrs =
            (; color = s.color, strokecolor = s.strokecolor, strokewidth = s.strokewidth)
        push!(prims, _Prim(:poly, pts, attrs))
    else
        # A dashed border is stroked separately, since `poly!`'s own stroke is
        # solid.
        push!(prims, _Prim(:poly, pts, (; color = s.color, strokewidth = 0.0f0)))
        attrs =
            (; color = s.strokecolor, linewidth = s.strokewidth, linestyle = s.linestyle)
        push!(prims, _Prim(:lines, pts, attrs))
    end
    attrs = (;
        text = s.label,
        align = (:center, :center),
        color = s.label_color,
        fontsize = s.fontsize,
        font = s.font,
    )
    return push!(prims, _Prim(:text, g.center, attrs))
end

# Data units in one unit of `node_radius`, `arrow_size`, and `circle_size`:
# half the layout's larger extent, so the layout spans 2 of them.
function _size_unit(positions::AbstractVector{Point2f})
    length(positions) <= 1 && return 1.0f0
    w = maximum(first, positions) - minimum(first, positions)
    h = maximum(last, positions) - minimum(last, positions)
    return max(w, h, 1.0f-3) / 2.0f0
end

# Everything to draw, in pixel space: every edge (with its label) first, so
# nodes appear on top, then every node with its label. `centers` are the
# projected node positions, `waypoints` each edge's projected explicit path (or
# `nothing`), `half_extents` and `marker_radii` the label-fitted node sizes
# (see `_node_sizes`), and `unit` the pixels in one unit of `node_radius`,
# `arrow_size`, and `circle_size`.
function _graph_primitives(
    cg::CausalGraph,
    centers::AbstractVector{Point2f},
    waypoints::AbstractVector,
    node_styles,
    edge_styles,
    half_extents::AbstractVector{NTuple{2,Float32}},
    marker_radii::AbstractVector{Float32},
    unit::Float32,
)
    n = length(centers)
    radii = [node_styles[i].radius for i = 1:n]
    half_extents = [
        radii[i] === nothing ? half_extents[i] : (radii[i] * unit, radii[i] * unit) for
        i = 1:n
    ]
    marker_radii = [radii[i] === nothing ? marker_radii[i] : radii[i] * unit for i = 1:n]
    geoms = [_NodeGeom(centers[i], node_styles[i].shape, half_extents[i]...) for i = 1:n]
    # The outline is drawn half a stroke further out than the node's size
    # (`drawn`), and the border's outer edge lies a whole stroke out
    # (`outer`). Edges stop, and route around other nodes, at that outer edge.
    drawn = [_inflate(geoms[i], node_styles[i].strokewidth / 2.0f0) for i = 1:n]
    outer = [_inflate(geoms[i], node_styles[i].strokewidth) for i = 1:n]

    # Arrowheads and circles scale with the typical node, by default.
    r_typical = sum(marker_radii) / n
    node_idx = Dict{Symbol,Int}(nd => i for (i, nd) in enumerate(cg.backend.nodes))
    fan_slots = _edge_fan_slots(cg.edges)

    prims = _Prim[]
    for (i, e) in enumerate(cg.edges)
        s = edge_styles[i]
        src, dst = node_idx[e.src], node_idx[e.dst]
        obstacles = Tuple{Point2f,Float32}[
            (centers[j], _circumradius(outer[j])) for j = 1:n if j != src && j != dst
        ]
        path = _edge_path(
            e,
            outer[src],
            outer[dst],
            obstacles,
            fan_slots[i],
            s.curvature,
            s.linewidth,
            waypoints[i];
            edge_gap = s.gap,
        )
        path === nothing && continue
        r_arrow = s.arrow_size === nothing ? 0.4f0 * r_typical : s.arrow_size * unit
        r_circle = s.circle_size === nothing ? 0.28f0 * r_typical : s.circle_size * unit
        g_src = _clip_geom(outer[src], e.src_end, s.linewidth, s.gap)
        g_dst = _clip_geom(outer[dst], e.dst_end, s.linewidth, s.gap)
        _push_edge!(prims, e, path, g_src, g_dst, r_arrow, r_circle, s)
        _push_edge_label!(prims, path, s)
    end
    for i = 1:n
        _push_node!(prims, drawn[i], node_styles[i])
    end
    return prims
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

# Largest scale (pixels per data unit) at which positions `xs`, each padded by
# its half-extent - `es` pixels plus `ds` data units - fit in `avail` pixels;
# `Inf32` when the positions don't spread out along this dimension, so it sets
# no limit.
function _fit_scale(
    xs::AbstractVector{Float32},
    es::AbstractVector{Float32},
    ds::AbstractVector{Float32},
    avail::Float32,
)
    span = maximum(xs) - minimum(xs)
    span < 1.0f-6 && return Inf32
    needed(s) = maximum(s .* (xs .+ ds) .+ es) - minimum(s .* (xs .- ds) .- es)
    # The nodes alone don't fit: let the positions fill the space anyway.
    needed(0.0f0) >= avail && return avail / span
    # needed(s) >= s * span, so the answer lies in [0, avail / span].
    lo, hi = 0.0f0, avail / span
    for _ = 1:50
        mid = (lo + hi) / 2.0f0
        needed(mid) <= avail ? (lo = mid) : (hi = mid)
    end
    return lo
end

# The data-space rectangle the Axis must show for every node to be drawn whole
# in a `viewport` of the given pixel size, at one scale in both directions:
# the node `centers` padded by their pixel `extents` (converted to data units
# at the largest scale that fits) and their `data_extents`, plus the `extra`
# points edges pass through.
function _limits_rect(
    centers::AbstractVector{Point2f},
    extents::AbstractVector{NTuple{2,Float32}},
    data_extents::AbstractVector{Float32},
    extra::AbstractVector{Point2f},
    viewport_size,
)
    xs, ys = first.(centers), last.(centers)
    ex, ey = first.(extents), last.(extents)
    ds = data_extents
    w, h = Float32.(viewport_size)
    s = w > 0 && h > 0 ? min(_fit_scale(xs, ex, ds, w), _fit_scale(ys, ey, ds, h)) : Inf32
    # A lone node, or no area to fit into yet: any scale will do.
    (isfinite(s) && s > 0) || (s = 1.0f0)

    lo = Point2f(minimum(xs .- ex ./ s .- ds), minimum(ys .- ey ./ s .- ds))
    hi = Point2f(maximum(xs .+ ex ./ s .+ ds), maximum(ys .+ ey ./ s .+ ds))
    for p in extra
        lo = min.(lo, p)
        hi = max.(hi, p)
    end
    return Makie.Rect2f(lo, hi - lo)
end

# Points a bowed or fanned edge reaches out to (its apex, in data space), so
# the limits leave room for them. A cubic Bezier with both handles offset by h
# peaks at 0.75h from the chord.
function _bow_apexes(cg::CausalGraph, positions, waypoints, edge_styles)
    node_idx = Dict{Symbol,Int}(nd => i for (i, nd) in enumerate(cg.backend.nodes))
    fan_slots = _edge_fan_slots(cg.edges)
    apexes = Point2f[]
    for (i, e) in enumerate(cg.edges)
        waypoints[i] === nothing || continue
        p0, p2 = positions[node_idx[e.src]], positions[node_idx[e.dst]]
        len = _norm2(p2 - p0)
        len < 1.0f-6 && continue
        c = edge_styles[i].curvature
        h = c !== nothing ? c * len : _fan_offset(fan_slots[i], len)
        h == 0.0f0 && continue
        nperp = Point2f(-(p2-p0)[2] / len, (p2-p0)[1] / len)
        push!(apexes, (p0 + p2) / 2.0f0 + 0.75f0 * h * nperp)
    end
    return apexes
end
