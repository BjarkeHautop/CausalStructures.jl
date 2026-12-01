# Style attributes: their built-in defaults, and resolving each one (a single
# value, or a `Dict` of per-node or per-edge values) to one value per node or
# per edge.

# Built-in defaults of the style attributes. The recipe takes its defaults from
# here, and a style `Dict` that matches neither a node or edge nor has a
# `:default` key falls back to the themed default, or to this one when the
# theme's value is itself a `Dict`.
const _STYLE_DEFAULTS = (;
    node_shape = :circle,
    node_radius = nothing,
    node_padding = 10.0,
    node_color = :white,
    node_strokecolor = :black,
    node_strokewidth = 2.0,
    node_linestyle = nothing,
    node_label_color = :black,
    node_label_fontsize = 14.0,
    node_label_font = :regular,
    edge_color = :black,
    arrow_fill = nothing,
    linewidth = 1.5,
    edge_linestyle = nothing,
    edge_gap = 0.0,
    curvature = nothing,
    arrow_size = nothing,
    circle_size = nothing,
    edge_label_color = :black,
    edge_label_fontsize = 12.0,
    edge_label_font = :regular,
    edge_label_shift = 0.5,
    edge_label_distance = nothing,
    edge_label_rotation = nothing,
)

# The recipe attributes each kind of style is resolved from.
const _NODE_ATTRS = (
    :node_labels,
    :node_shape,
    :node_radius,
    :node_padding,
    :node_color,
    :node_strokecolor,
    :node_strokewidth,
    :node_linestyle,
    :node_label_color,
    :node_label_fontsize,
    :node_label_font,
)
const _EDGE_ATTRS = (
    :edge_color,
    :arrow_fill,
    :linewidth,
    :edge_linestyle,
    :edge_gap,
    :curvature,
    :arrow_size,
    :circle_size,
    :edge_labels,
    :edge_label_color,
    :edge_label_fontsize,
    :edge_label_font,
    :edge_label_shift,
    :edge_label_distance,
    :edge_label_rotation,
)

# What each style attribute falls back to in `scene`: its themed default (a
# `CausalGraphPlot` theme entry, else the recipe default, following
# `@inherit`), or the built-in default when that is itself a `Dict`.
function _style_fallbacks(scene)
    names = keys(_STYLE_DEFAULTS)
    themed = map(names) do name
        value = Makie.lookup_default(CausalGraphPlot, scene, name)
        value isa AbstractDict ? _STYLE_DEFAULTS[name] : value
    end
    return NamedTuple{names}(themed)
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

# Whether a style Dict key is a group of keys, e.g. `[:X, :Y] => :gold`. Only
# vectors and sets are groups: a tuple is already an edge's `(src, dst)` key.
_is_group(key) = key isa AbstractVector || key isa AbstractSet

# The entry of the style Dict `val` for `key`, wrapped in `Some`: its own
# entry, else that of the group containing it, else `nothing`. Two groups
# containing `key` must agree on its value.
function _lookup_style(val::AbstractDict, key)
    haskey(val, key) && return Some(val[key])
    found = nothing
    found_group = nothing
    for (group, v) in val
        _is_group(group) && key in group || continue
        found === nothing ||
            isequal(something(found), v) ||
            throw(
                ArgumentError(
                    "Style Dict groups $(repr(found_group)) and $(repr(group)) both " *
                    "contain $(repr(key)) but give it different values.",
                ),
            )
        found = Some(v)
        found_group = group
    end
    return found
end

# Resolve a per-edge style attribute: a scalar, or a Dict keyed by CausalEdge,
# (src, dst) tuple, edge type, or :default, most specific first. Each key may
# also appear in a group (see `_is_group`), which a key of its own outranks.
function _resolve_edge(val, e::CausalEdge, fallback)
    val isa AbstractDict || return val
    for key in (e, (e.src, e.dst), (e.dst, e.src), _edge_type(e), :default)
        found = _lookup_style(val, key)
        found === nothing || return something(found)
    end
    return fallback
end

# Resolve a per-node style attribute: either a scalar, or a Dict keyed by node
# name or a group of node names (see `_is_group`), with :default as a fallback.
function _resolve_node(val, node::Symbol, fallback)
    val isa AbstractDict || return val
    found = _lookup_style(val, node)
    found === nothing || return something(found)
    haskey(val, :default) && return val[:default]
    return fallback
end

# Range check for a resolved numeric style value, e.g.
# `_check_value(r > 0, "node_radius", r, "node :A", "positive")`.
function _check_value(ok::Bool, name, val, target, requirement)
    ok || throw(ArgumentError("$name must be $requirement, got $val for $target."))
    return val
end

_maybe_float32(x) = x === nothing ? nothing : Float32(x)

# A node's resolved style; sizes are in pixels. Concrete field types keep the
# recipe's `node_styles` output one type whatever the attributes are set to,
# as its compute node requires (e.g. `node_radius` going from `nothing` to a
# number).
Base.@kwdef struct _NodeStyle
    label::Any
    shape::Symbol
    radius::Union{Nothing,Float32}
    padding::Float32
    color::Any
    strokecolor::Any
    strokewidth::Float32
    linestyle::Any
    label_color::Any
    fontsize::Float32
    font::Any
end

# An edge's resolved style, as `_NodeStyle` for a node.
Base.@kwdef struct _EdgeStyle
    color::Any
    fill::Any
    linewidth::Float32
    linestyle::Any
    gap::Float32
    curvature::Union{Nothing,Float32}
    arrow_size::Union{Nothing,Float32}
    circle_size::Union{Nothing,Float32}
    label::Union{Nothing,String}
    label_color::Any
    label_fontsize::Float32
    label_font::Any
    label_shift::Float32
    label_distance::Union{Nothing,Float32}
    label_rotation::Union{Nothing,Float32}
end

# One resolved, validated style per node, from the attribute values `a` (keyed
# as in `_NODE_ATTRS`) and the fallbacks `fb` (see `_style_fallbacks`).
function _node_styles(nodes::AbstractVector{Symbol}, a::NamedTuple, fb::NamedTuple)
    return _NodeStyle[_node_style(nd, a, fb) for nd in nodes]
end

function _node_style(nd::Symbol, a::NamedTuple, fb::NamedTuple)
    get_style(name) = _resolve_node(a[name], nd, fb[name])
    target = "node $(repr(nd))"

    shape = Symbol(get_style(:node_shape))
    shape in _NODE_SHAPES || error(
        "Unknown node_shape $(repr(shape)) for node $(repr(nd)). Available: " *
        join(map(repr, _NODE_SHAPES), ", ") *
        ".",
    )
    radius = get_style(:node_radius)
    radius === nothing ||
        _check_value(radius > 0, "node_radius", radius, target, "positive")
    # Only a node sized to fit its label uses its padding.
    padding = get_style(:node_padding)
    radius === nothing &&
        _check_value(padding >= 0, "node_padding", padding, target, "non-negative")
    strokewidth = get_style(:node_strokewidth)
    _check_value(strokewidth >= 0, "node_strokewidth", strokewidth, target, "non-negative")

    label =
        a.node_labels === nothing ? string(nd) :
        _resolve_node(a.node_labels, nd, string(nd))
    return _NodeStyle(;
        label,
        shape,
        radius = _maybe_float32(radius),
        padding = Float32(padding),
        color = get_style(:node_color),
        strokecolor = get_style(:node_strokecolor),
        strokewidth = Float32(strokewidth),
        linestyle = get_style(:node_linestyle),
        label_color = get_style(:node_label_color),
        fontsize = Float32(get_style(:node_label_fontsize)),
        font = get_style(:node_label_font),
    )
end

# One resolved, validated style per edge, as `_node_styles` does per node.
function _edge_styles(edges::AbstractVector{CausalEdge}, a::NamedTuple, fb::NamedTuple)
    return _EdgeStyle[_edge_style(e, a, fb) for e in edges]
end

function _edge_style(e::CausalEdge, a::NamedTuple, fb::NamedTuple)
    get_style(name) = _resolve_edge(a[name], e, fb[name])
    target = "edge $(e)"

    linewidth = get_style(:linewidth)
    _check_value(linewidth >= 0, "linewidth", linewidth, target, "non-negative")
    gap = get_style(:edge_gap)
    _check_value(gap >= 0, "edge_gap", gap, target, "non-negative")
    arrow_size = get_style(:arrow_size)
    arrow_size === nothing ||
        _check_value(arrow_size >= 0, "arrow_size", arrow_size, target, "non-negative")
    circle_size = get_style(:circle_size)
    circle_size === nothing ||
        _check_value(circle_size >= 0, "circle_size", circle_size, target, "non-negative")

    # Only a labelled edge uses the label styling.
    label = a.edge_labels === nothing ? nothing : _resolve_edge(a.edge_labels, e, nothing)
    shift = get_style(:edge_label_shift)
    label === nothing ||
        _check_value(0 <= shift <= 1, "edge_label_shift", shift, target, "between 0 and 1")

    color = get_style(:edge_color)
    return _EdgeStyle(;
        color,
        fill = something(get_style(:arrow_fill), color),
        linewidth = Float32(linewidth),
        linestyle = get_style(:edge_linestyle),
        gap = Float32(gap),
        curvature = _maybe_float32(get_style(:curvature)),
        arrow_size = _maybe_float32(arrow_size),
        circle_size = _maybe_float32(circle_size),
        label = label === nothing ? nothing : string(label),
        label_color = get_style(:edge_label_color),
        label_fontsize = Float32(get_style(:edge_label_fontsize)),
        label_font = get_style(:edge_label_font),
        label_shift = Float32(shift),
        label_distance = _maybe_float32(get_style(:edge_label_distance)),
        label_rotation = _maybe_float32(get_style(:edge_label_rotation)),
    )
end
