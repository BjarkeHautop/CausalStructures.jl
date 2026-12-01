# Node geometry: shapes, boundary hit-testing, and label-fit sizing.

const _NODE_SHAPES = (:circle, :square, :ellipse, :rect)

_is_round_family(shape::Symbol) = shape === :circle || shape === :ellipse
_is_fixed_aspect(shape::Symbol) = shape === :circle || shape === :square

struct _NodeGeom
    center::Point2f
    shape::Symbol
    hw::Float32
    hh::Float32
end

_inflate(g::_NodeGeom, pad::Float32) = _NodeGeom(g.center, g.shape, g.hw + pad, g.hh + pad)

# Edge routing treats nodes as circular/elliptical obstacles, so a box/rect
# uses its corner-to-center distance instead.
function _circumradius(g::_NodeGeom)
    _is_round_family(g.shape) && return max(g.hw, g.hh)
    return sqrt(g.hw^2 + g.hh^2)
end

function _boundary_distance(g::_NodeGeom, dir::Point2f)
    c, s = abs(dir[1]), abs(dir[2])
    if _is_round_family(g.shape)
        denom = sqrt((g.hh * c)^2 + (g.hw * s)^2)
        return denom < 1.0f-6 ? min(g.hw, g.hh) : g.hw * g.hh / denom
    end
    tx = c < 1.0f-6 ? Inf32 : g.hw / c
    ty = s < 1.0f-6 ? Inf32 : g.hh / s
    return min(tx, ty)
end

# < 1 inside, > 1 outside, so one bisection clips a curve against either shape.
function _radial_fraction(g::_NodeGeom, p::Point2f)
    v = p - g.center
    n = _norm2(v)
    n < 1.0f-6 && return 0.0f0
    return n / _boundary_distance(g, Point2f(v[1] / n, v[2] / n))
end

# Distance from `p` to the node shape `g`, 0 inside it. An ellipse is measured
# against its polygon (see `_shape_polygon`).
function _shape_distance(g::_NodeGeom, p::Point2f)
    _radial_fraction(g, p) <= 1.0f0 && return 0.0f0
    if !_is_round_family(g.shape)
        dx = max(abs(p[1] - g.center[1]) - g.hw, 0.0f0)
        dy = max(abs(p[2] - g.center[2]) - g.hh, 0.0f0)
        return sqrt(dx^2 + dy^2)
    end
    g.hw == g.hh && return _norm2(p - g.center) - g.hw
    poly = _shape_polygon(g)
    return minimum(_point_segment_dist(p, poly[i], poly[i+1])[1] for i = 1:(length(poly)-1))
end

function _shape_polygon(g::_NodeGeom; n::Int = 60)
    if !_is_round_family(g.shape)
        x, y = g.center[1], g.center[2]
        return [
            Point2f(x - g.hw, y - g.hh),
            Point2f(x + g.hw, y - g.hh),
            Point2f(x + g.hw, y + g.hh),
            Point2f(x - g.hw, y + g.hh),
            Point2f(x - g.hw, y - g.hh),
        ]
    end
    return [
        Point2f(
            g.center[1] + g.hw * cos(2.0f0 * Float32(π) * i / n),
            g.center[2] + g.hh * sin(2.0f0 * Float32(π) * i / n),
        ) for i = 0:n
    ]
end

# Each node's size inside its border, as pixel half-extents, and the radius
# its arrowheads and circle markers scale with, from the resolved node styles
# (see `_node_styles`), for the nodes sized to fit their label: a
# one-character circle node at its font size, so long labels don't inflate
# them. Nodes with a fixed `node_radius` get zeros here and their size in
# `_graph_primitives`, which knows the scale.
function _node_sizes(styles)
    half_extents = Vector{NTuple{2,Float32}}(undef, length(styles))
    marker_radii = Vector{Float32}(undef, length(styles))
    for (i, s) in enumerate(styles)
        if s.radius !== nothing
            half_extents[i] = (0.0f0, 0.0f0)
            marker_radii[i] = 0.0f0
        else
            hw, hh = _text_fit_pixel_size(s.label, s.shape, s.fontsize, s.font, s.padding)
            half_extents[i] = (max(6.0f0, hw), max(6.0f0, hh))
            ref, _ = _text_fit_pixel_size("X", :circle, s.fontsize, s.font, s.padding)
            marker_radii[i] = max(6.0f0, ref)
        end
    end
    return half_extents, marker_radii
end

# LaTeXStrings and `rich` text are measured through their string form, which
# is approximate but keeps sizing finite.
function _text_pixel_size(label, fontsize::Real, font)
    s = label isa AbstractString ? String(label) : string(label)
    lines = split(s, '\n')
    f = _resolve_font(font)
    w = 0.0f0
    h = 0.0f0
    for line in lines
        bb = try
            Makie.text_bb(isempty(line) ? " " : String(line), f, Float32(fontsize))
        catch
            nothing
        end
        lw, lh =
            bb === nothing ? (Float32(fontsize) * length(line) * 0.6f0, Float32(fontsize)) :
            (Float32(Makie.widths(bb)[1]), Float32(Makie.widths(bb)[2]))
        w = max(w, lw)
        h = max(h, lh)
    end
    # 1.2 is a fixed approximation good enough for sizing the node's fitted box.
    return w, h * (1.0f0 + 1.2f0 * (length(lines) - 1))
end

# Half-extents (pixels) fitting `label` inside a node of the given shape, with
# `padding` clear on every side.
function _text_fit_pixel_size(label, shape::Symbol, fontsize::Real, font, padding::Real)
    w, h = _text_pixel_size(label, fontsize, font)
    pad = Float32(padding)

    # A round/elliptical node needs the text box inscribed in the ellipse:
    # hw = w/sqrt(2), hh = h/sqrt(2).
    hw, hh = if _is_round_family(shape)
        w / sqrt(2.0f0) + pad, h / sqrt(2.0f0) + pad
    else
        0.5f0 * w + pad, 0.5f0 * h + pad
    end

    _is_fixed_aspect(shape) || return hw, hh
    hi = max(hw, hh)
    return hi, hi
end
