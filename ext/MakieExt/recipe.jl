# A NamedTuple-valued recipe attribute (`layout_kwargs`) arrives here as a
# `Makie.Attributes` wrapping each field in its own Observable, rather than
# the plain NamedTuple that was assigned - unwrap it back to one.
_materialize_kwargs(nt::NamedTuple) = nt
_materialize_kwargs(a::Makie.Attributes) = NamedTuple(k => v[] for (k, v) in pairs(a))

Makie.@recipe CausalGraphPlot (graph,) begin
    """Node position layout: `Makie.automatic`, a layout method `Symbol` (see [`layout`](@ref)), or precomputed positions."""
    layout = Makie.automatic
    """Extra keywords forwarded to the chosen layout algorithm."""
    layout_kwargs = (;)
    """Per-node label text; defaults to the node's name."""
    node_labels = nothing
    """Per-node marker shape: `:circle`, `:square`, `:ellipse`, or `:rect`."""
    node_shape = _STYLE_DEFAULTS.node_shape
    """Fixed node radius, overriding automatic label-fit sizing; `nothing` fits the node to its label."""
    node_radius = _STYLE_DEFAULTS.node_radius
    """Padding around a node's label used when sizing the node automatically."""
    node_padding = _STYLE_DEFAULTS.node_padding
    """Arrowhead size; defaults to a fraction of the typical node radius."""
    arrow_size = _STYLE_DEFAULTS.arrow_size
    """Open-circle (`o`) endpoint size; defaults to a fraction of the typical node radius."""
    circle_size = _STYLE_DEFAULTS.circle_size
    """Node fill color."""
    node_color = _STYLE_DEFAULTS.node_color
    """Node outline color."""
    node_strokecolor = _STYLE_DEFAULTS.node_strokecolor
    """Node outline width."""
    node_strokewidth = _STYLE_DEFAULTS.node_strokewidth
    """Node outline line style."""
    node_linestyle = _STYLE_DEFAULTS.node_linestyle
    """Edge line color; inherits the active theme's `linecolor` by default."""
    edge_color = @inherit linecolor _STYLE_DEFAULTS.edge_color
    """Arrowhead fill color; defaults to the edge's own color."""
    arrow_fill = _STYLE_DEFAULTS.arrow_fill
    """Edge line width."""
    linewidth = _STYLE_DEFAULTS.linewidth
    """Edge line style."""
    edge_linestyle = _STYLE_DEFAULTS.edge_linestyle
    """Extra space (in pixels) left between each end of an edge and the node border."""
    edge_gap = _STYLE_DEFAULTS.edge_gap
    """Per-edge curvature amount for curved edge routing."""
    curvature = _STYLE_DEFAULTS.curvature
    """Explicit waypoints overriding an edge's drawn route."""
    edge_paths = nothing
    """Node label text color."""
    node_label_color = _STYLE_DEFAULTS.node_label_color
    """Node label font size."""
    node_label_fontsize = _STYLE_DEFAULTS.node_label_fontsize
    """Node label font."""
    node_label_font = _STYLE_DEFAULTS.node_label_font
    """Per-edge label text."""
    edge_labels = nothing
    """Edge label text color; inherits the active theme's `textcolor` by default."""
    edge_label_color = @inherit textcolor _STYLE_DEFAULTS.edge_label_color
    """Edge label font size."""
    edge_label_fontsize = _STYLE_DEFAULTS.edge_label_fontsize
    """Edge label font."""
    edge_label_font = _STYLE_DEFAULTS.edge_label_font
    """Fractional position of an edge label along its path (0 = source, 1 = destination)."""
    edge_label_shift = _STYLE_DEFAULTS.edge_label_shift
    """Perpendicular offset (in pixels) of an edge label from its edge; defaults to the label's own font size."""
    edge_label_distance = _STYLE_DEFAULTS.edge_label_distance
    """Edge label rotation angle; defaults to following the edge's local tangent."""
    edge_label_rotation = _STYLE_DEFAULTS.edge_label_rotation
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
an edge-type symbol, checked in that order. Any of these keys can also be a
vector of them, e.g. `[:X, :Y]` or `[(:A, :X), (:X, :Y)]`, to style several
nodes/edges at once; a node's or edge's own key outranks such a group. Both
fall back to a `:default` key.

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
| `edge_gap`       | `0.0`     | extra space between each edge end and the node border |
| `curvature`     | `nothing` | how far an edge bows; also disables automatic routing around other nodes |
| `edge_paths`     | `nothing` | explicit waypoints overriding an edge's drawn route |
| `arrow_size`     | `nothing` | arrowhead length; `nothing` scales with `node_radius`, or with the label font size for text-fit nodes |
| `circle_size`    | `nothing` | open-circle (`o`) endpoint radius; `nothing` scales like `arrow_size` |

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

# The exception a compute-graph callback threw, without the `ResolveException`
# layers ComputePipeline wraps it in, so a bad attribute value raises the same
# `ArgumentError` it would anywhere else.
function _unwrap_resolve_exception(e)
    while e isa Makie.ComputePipeline.ResolveException
        e = e.error
    end
    return e
end

function _new_child!(plot, p::_Prim)
    if p.kind === :poly
        return Makie.poly!(plot, p.arg; space = :pixel, p.attrs...)
    elseif p.kind === :lines
        return Makie.lines!(plot, p.arg; space = :pixel, p.attrs...)
    else
        return Makie.text!(plot, p.arg; space = :pixel, p.attrs...)
    end
end

# What a child plot must match for `p` to update it in place: its kind,
# which attributes it has, and whether a line is solid.
_structure(p::_Prim) =
    (p.kind, keys(p.attrs), get(p.attrs, :linestyle, nothing) === nothing)

# Brings the drawn `children` of `plot` in line with `prims`. When only data
# changed - positions after a zoom or resize, colors, sizes - each child is
# updated in place with `update!`, as any Makie plot is. When the set of children
# changed (an edge dropped, a label added, a border dashed), they are all
# replaced, in drawing order; if `plot` is already on screen, the new ones are
# inserted into the screen and the old ones deleted from it.
function _sync_children!(
    plot,
    children::Vector{Any},
    structure::Vector{Any},
    prims,
    on_screen,
)
    if map(_structure, prims) == structure
        for (child, p) in zip(children, prims)
            Makie.update!(child, p.arg; p.attrs...)
        end
        return
    end
    scene = Makie.parent_scene(plot)
    for child in children
        filter!(x -> x !== child, plot.plots)
        delete!(scene, child)
    end
    empty!(children)
    for p in prims
        child = _new_child!(plot, p)
        push!(children, child)
        if on_screen
            for screen in scene.current_screens
                Base.invokelatest(insert!, screen, scene, child)
            end
        end
    end
    empty!(structure)
    append!(structure, map(_structure, prims))
    return
end

# The recipe is a pipeline of compute nodes, so each stage reruns only when
# its own inputs change:
#
#   graph, layout, layout_kwargs, edge_paths --> node_positions, edge_waypoints
#   graph, node style attributes             --> node_styles --> node sizes
#   graph, edge style attributes             --> edge_styles
#   positions, sizes, viewport               --> limits_rect (data space)
#   positions + waypoints, camera            --> anchor_pixels
#   anchor_pixels, styles, sizes             --> primitives (pixel space)
#
# So a style change doesn't rerun the layout algorithm, and a zoom or resize
# (a camera or viewport change) only redoes the pixel-space geometry.
function Makie.plot!(plot::CausalGraphPlot)
    attrs = plot.attributes
    scene = Makie.parent_scene(plot)
    Makie.add_input!(attrs, :viewport, scene.compute[:viewport])
    # The positions are in data space; `register_projected_positions!` below
    # reads this to apply the Axis's transformations to them.
    Makie.add_constant!(attrs, :space, :data)

    map!(
        attrs,
        [:graph, :layout, :layout_kwargs, :edge_paths],
        [:node_positions, :edge_waypoints],
    ) do cg, layout, layout_kwargs, edge_paths
        isempty(cg.backend.nodes) && error("Cannot plot an empty graph (0 nodes).")
        return _layout_positions(cg, layout, _materialize_kwargs(layout_kwargs), edge_paths)
    end

    map!(attrs, [:graph, _NODE_ATTRS...], :node_styles) do cg, values...
        a = NamedTuple{_NODE_ATTRS}(values)
        return _node_styles(cg.backend.nodes, a, _style_fallbacks(scene))
    end
    map!(attrs, [:graph, _EDGE_ATTRS...], :edge_styles) do cg, values...
        a = NamedTuple{_EDGE_ATTRS}(values)
        return _edge_styles(cg.edges, a, _style_fallbacks(scene))
    end
    map!(_node_sizes, attrs, [:node_styles], [:node_half_extents, :marker_radii])

    map!(
        attrs,
        [
            :graph,
            :node_positions,
            :edge_waypoints,
            :node_styles,
            :node_half_extents,
            :edge_styles,
            :viewport,
        ],
        :limits_rect,
    ) do cg, positions, waypoints, node_styles, half_extents, edge_styles, viewport
        # Nodes reach out to the border's outer edge, a whole stroke past
        # their size. A fixed `node_radius` is in data units (see `_size_unit`).
        extents =
            [half_extents[i] .+ node_styles[i].strokewidth for i in eachindex(half_extents)]
        unit = _size_unit(positions)
        data_extents = Float32[something(st.radius, 0.0f0) * unit for st in node_styles]
        extra = vcat(
            Point2f[],
            (wp for wp in waypoints if wp !== nothing)...,
            _bow_apexes(cg, positions, waypoints, edge_styles),
        )
        return _limits_rect(positions, extents, data_extents, extra, Makie.widths(viewport))
    end

    # Node positions and every waypoint, projected to pixels in one go, then
    # a point one data unit right of and above the first node, for the scale.
    map!(attrs, [:node_positions, :edge_waypoints], :anchor_points) do positions, waypoints
        p = positions[1]
        return vcat(
            positions,
            (wp for wp in waypoints if wp !== nothing)...,
            [p + Point2f(1, 0), p + Point2f(0, 1)],
        )
    end
    Makie.register_projected_positions!(
        plot,
        Point2f;
        input_name = :anchor_points,
        output_name = :anchor_pixels,
        output_space = :pixel,
    )

    map!(
        attrs,
        [
            :graph,
            :node_positions,
            :anchor_pixels,
            :edge_waypoints,
            :node_styles,
            :edge_styles,
            :node_half_extents,
            :marker_radii,
        ],
        :primitives,
    ) do cg,
    positions,
    pixels,
    waypoints,
    node_styles,
    edge_styles,
    half_extents,
    marker_radii
        n = length(node_styles)
        # Pixels per data unit: the smaller of the two directions, should the
        # Axis stretch one.
        scale = min(_norm2(pixels[end-1] - pixels[1]), _norm2(pixels[end] - pixels[1]))
        centers = pixels[1:n]
        offset = n
        projected = map(waypoints) do wp
            wp === nothing && return nothing
            pts = pixels[(offset+1):(offset+length(wp))]
            offset += length(wp)
            return pts
        end
        return _graph_primitives(
            cg,
            centers,
            projected,
            node_styles,
            edge_styles,
            half_extents,
            marker_radii,
            Float32(scale * _size_unit(positions)),
        )
    end

    # Resolve once here, so an invalid attribute raises its own exception
    # rather than ComputePipeline's wrapper around it.
    prims = try
        plot.primitives[]
    catch e
        throw(_unwrap_resolve_exception(e))
    end
    children, structure = Any[], Any[]
    _sync_children!(plot, children, structure, prims, false)
    # Later updates come once `plot` has been added to its scene, so any new
    # children go straight to the screens it is on.
    Makie.on(plot.primitives) do prims
        _sync_children!(plot, children, structure, prims, true)
    end
    return plot
end

# Everything is drawn in pixel space, so the Axis's automatic limits take the
# room the graph needs from these rather than from the children.
Makie.data_limits(plot::CausalGraphPlot) = Makie.Rect3d(plot.limits_rect[])
Makie.boundingbox(plot::CausalGraphPlot, space::Symbol = :data) =
    Makie.apply_transform_and_model(plot, Makie.data_limits(plot))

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
edge-type symbol, or `:default`, and either kind of `Dict` may use a vector
of keys to style several nodes/edges at once (e.g. `Dict([:X, :Y] => :gold)`).
`layout_kwargs` is a `NamedTuple` of extra
keywords forwarded to the chosen layout algorithm, e.g.
`layout_kwargs = (; seed = 1)`.

To keep the layout's own proportions in an `Axis` of your own, give it
`autolimitaspect = 1`.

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
- `stretch_to_fig_size::Bool = false`: stretch the layout to fill `fig_size` rather
  than keep its own proportions; `Makie.plot` only.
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
Makie.plot(dag; node_color = Dict([:X, :Y] => :gold))
Makie.plot(dag; node_shape = :rect, node_labels = Dict(:A => "Age at\\nbaseline"))
Makie.plot(dag; curvature = Dict((:A, :Y) => 0.3))
Makie.plot(dag; title = "My DAG", layout = :spring, layout_kwargs = (; seed = 1))

# Compose two graphs into one figure:
fig = Figure()
Makie.plot!(Axis(fig[1, 1]; autolimitaspect = 1), dag)
Makie.plot!(Axis(fig[1, 2]; autolimitaspect = 1), dag; node_color = :salmon)
Makie.hidedecorations!.(fig.content)
Makie.hidespines!.(fig.content)
```
"""
function Makie.plot(
    cg::CausalGraph;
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

    fig = Makie.Figure(;
        size = (round(Int, fig_size[1]), round(Int, fig_size[2])),
        figure_padding = outer_margin,
    )
    # One data unit spans as many pixels across as up, unless stretching. This
    # keeps the whole figure for the Axis (unlike `DataAspect`), so the
    # limits fit the space actually available.
    axis_kwargs = Dict{Symbol,Any}(:autolimitaspect => stretch_to_fig_size ? nothing : 1)
    if title !== nothing
        axis_kwargs[:title] = title
        axis_kwargs[:titlegap] = Float32(title_gap)
        title_fontsize !== nothing && (axis_kwargs[:titlesize] = Float32(title_fontsize))
        title_color !== nothing && (axis_kwargs[:titlecolor] = title_color)
    end
    ax = Makie.Axis(fig[1, 1]; axis_kwargs...)
    Makie.hidedecorations!(ax)
    Makie.hidespines!(ax)

    plt = Makie.plot!(ax, cg; kwargs...)
    # Set the limits now rather than when first displayed, so the returned
    # plot already holds its final geometry.
    Makie.reset_limits!(ax)
    return Makie.FigureAxisPlot(fig, ax, plt)
end
