# Exercises MakieExt (drawing, routing, fan-out, styling).

@testitem "Makie.plot: draws every edge type without error" tags = [:unit, :plot] begin
    using Makie
    using NetworkLayout

    g = UNKNOWN(
        directed(:A, :B),
        undirected(:B, :C),
        bidirected(:C, :D),
        partially_directed(:D, :E),
        partially_undirected(:E, :F),
        partial(:F, :A),
    )
    fig = Makie.plot(g; layout = :stress)
    @test fig isa Makie.FigureAxisPlot
end

@testitem "Makie.plot: routes an edge around an obstacle node" tags = [:unit, :plot] begin
    using Makie
    using NetworkLayout

    # B sits on the straight A--C chord, forcing _route_edge_path to bend it.
    g = DAG(directed(:A, :C), node(:B))
    fig = Makie.plot(g; layout = [(0.0, 0.0), (1.0, 0.0), (2.0, 0.0)])
    @test fig isa Makie.FigureAxisPlot
end

@testitem "Makie.plot: fans out multiple edges between the same pair" tags = [:unit, :plot] begin
    using Makie
    using NetworkLayout

    admg = ADMG(directed(:X, :Y), bidirected(:X, :Y))
    fig = Makie.plot(admg; layout = :stress)
    @test fig isa Makie.FigureAxisPlot
end

@testitem "Makie.plot: resolves per-edge and per-node style dicts" tags = [:unit, :plot] begin
    using Makie
    using NetworkLayout

    admg = ADMG(directed(:X, :Y), bidirected(:X, :Y))

    fig = Makie.plot(
        admg;
        layout = :stress,
        edge_color = Dict((:X, :Y) => :red, :bidirected => :blue, :default => :green),
        linewidth = Dict(:directed => 2.0, :default => 1.0),
        node_color = Dict(:X => :pink, :default => :white),
        node_strokecolor = Dict(:X => :orange),
        node_strokewidth = Dict(:X => 3.0),
        node_label_color = Dict(:Y => :navy),
        node_label_fontsize = Dict(:Y => 20.0),
        node_label_font = Dict(:Y => :bold),
    )
    @test fig isa Makie.FigureAxisPlot

    # No :default and no matching key/type => falls back to the hard-coded color.
    fig_fallback = Makie.plot(admg; layout = :stress, edge_color = Dict((:A, :Z) => :red))
    @test fig_fallback isa Makie.FigureAxisPlot
end

@testitem "Makie.plot: edge_color/edge_label_color inherit the active Makie theme, node_color/node_label_color don't" tags =
    [:unit, :plot] begin
    using Makie
    using NetworkLayout

    dag = DAG(directed(:A, :B))

    _, _, plt_default = Makie.plot(dag; layout = :stress)
    @test plt_default.edge_color[] == :black
    @test plt_default.edge_label_color[] == :black
    @test plt_default.node_color[] == :white
    @test plt_default.node_label_color[] == :black

    Makie.with_theme(Makie.theme_black()) do
        # `linecolor`/`textcolor`-backed marks pick up the dark theme...
        _, _, plt_black = Makie.plot(dag; layout = :stress)
        @test plt_black.edge_color[] == :white
        @test plt_black.edge_label_color[] == :white

        # ...but node fill/label stay fixed, so a label is never rendered
        # in the same color as the node it sits on.
        @test plt_black.node_color[] == :white
        @test plt_black.node_label_color[] == :black

        # An explicit color still overrides the inherited theme color.
        _, _, plt_override = Makie.plot(dag; layout = :stress, edge_color = :red)
        @test plt_override.edge_color[] == :red
    end

    # Reverts once the theme block exits.
    _, _, plt_after = Makie.plot(dag; layout = :stress)
    @test plt_after.edge_color[] == :black
    @test plt_after.node_color[] == :white
    @test plt_after.node_label_color[] == :black
end

@testitem "Makie.plot: title options" tags = [:unit, :plot] begin
    using Makie
    using NetworkLayout

    dag = DAG(directed(:A, :B))
    fig_no_title = Makie.plot(dag; layout = :stress)
    @test fig_no_title isa Makie.FigureAxisPlot

    fig_title = Makie.plot(
        dag;
        layout = :stress,
        title = "My DAG",
        title_fontsize = 20,
        title_color = :navy,
    )
    @test fig_title isa Makie.FigureAxisPlot
end

@testitem "Makie.plot: accepts a custom position vector, errors on length mismatch" tags =
    [:unit, :plot] begin
    using Makie
    using NetworkLayout

    dag = DAG(directed(:A, :B))
    fig = Makie.plot(dag; layout = [(0.0, 0.0), (1.0, 1.0)])
    @test fig isa Makie.FigureAxisPlot

    @test_throws ErrorException Makie.plot(dag; layout = [(0.0, 0.0)])
end

@testitem "Makie.plot: errors on an empty graph" tags = [:unit, :plot] begin
    using Makie
    using NetworkLayout

    empty_g = DAG()
    @test_throws ErrorException Makie.plot(empty_g)
end

@testitem "Makie.plot: explicit geometry keyword overrides" tags = [:unit, :plot] begin
    using Makie
    using NetworkLayout

    dag = DAG(directed(:A, :B))
    fig = Makie.plot(
        dag;
        layout = :stress,
        node_radius = 0.3,
        arrow_size = 0.1,
        circle_size = 0.05,
    )
    @test fig isa Makie.FigureAxisPlot
end

@testitem "Makie.plot: text-fit node sizing grows for longer labels" tags = [:unit, :plot] begin
    using Makie
    using NetworkLayout

    ext = Base.get_extension(CausalStructures, :MakieExt)
    short = ext._text_fit_pixel_size("A", :circle, 14.0f0, :regular, 4.0f0)
    long = ext._text_fit_pixel_size("Exposure", :circle, 14.0f0, :regular, 4.0f0)
    @test long[1] > short[1]

    # Default (node_radius = nothing): a graph with long labels plots without
    # error, with node circles sized per label instead of uniformly.
    dag = DAG(directed(:Exposure, :Y_outcome))
    fig = Makie.plot(dag; layout = :stress)
    @test fig isa Makie.FigureAxisPlot

    # Explicit node_radius overrides text-fit sizing back to a uniform value.
    fig2 = Makie.plot(dag; layout = :stress, node_radius = 0.1)
    @test fig2 isa Makie.FigureAxisPlot
end

@testitem "MakieExt: node sizing rounds out to equal sides for short labels" tags =
    [:unit, :plot] begin
    using Makie

    ext = Base.get_extension(CausalStructures, :MakieExt)

    # :circle/:square always come out equal-sided, whatever the label.
    for shape in (:circle, :square)
        hw, hh = ext._text_fit_pixel_size("X", shape, 14.0f0, :regular, 10.0f0)
        @test hw ≈ hh
        hw, hh = ext._text_fit_pixel_size("Birth weight", shape, 14.0f0, :regular, 4.0f0)
        @test hw ≈ hh
    end

    # :ellipse/:rect stretch to fit an oblong label instead.
    for shape in (:ellipse, :rect)
        hw, hh = ext._text_fit_pixel_size("Birth weight", shape, 14.0f0, :regular, 4.0f0)
        @test hw > hh
    end
end

@testitem "MakieExt: _limits_rect leaves room for every node at one scale" tags =
    [:unit, :plot] begin
    using Makie
    using Makie: Point2f

    ext = Base.get_extension(CausalStructures, :MakieExt)
    none = Point2f[]

    # Two nodes 2 units apart, 40 px out from their centers, in 400 x 300 px:
    # 2s + 80 = 400 gives 160 px per unit, so 40 px is 0.25 units.
    rect = ext._limits_rect(
        [Point2f(0, 0), Point2f(2, 0)],
        [(40.0f0, 40.0f0), (40.0f0, 40.0f0)],
        zeros(Float32, 2),
        none,
        (400, 300),
    )
    @test Makie.origin(rect) ≈ Point2f(-0.25, -0.25) atol = 1.0f-4
    @test Makie.widths(rect) ≈ Point2f(2.5, 0.5) atol = 1.0f-4

    # The scarcer dimension sets the scale: the same nodes stacked vertically
    # in 400 x 200 px get 60 px per unit (2s + 80 = 200).
    rect = ext._limits_rect(
        [Point2f(0, 0), Point2f(0, 2)],
        [(40.0f0, 40.0f0), (40.0f0, 40.0f0)],
        zeros(Float32, 2),
        none,
        (400, 200),
    )
    @test Makie.widths(rect)[2] ≈ 2 + 80 / 60 atol = 1.0f-3

    # Extra points (edge waypoints, bowed-edge apexes) widen the rectangle.
    rect = ext._limits_rect(
        [Point2f(0, 0), Point2f(2, 0)],
        [(40.0f0, 40.0f0), (40.0f0, 40.0f0)],
        zeros(Float32, 2),
        [Point2f(1, 3)],
        (400, 300),
    )
    @test Makie.origin(rect)[2] + Makie.widths(rect)[2] ≈ 3

    # Extents in data units (a fixed `node_radius`) add as they are.
    rect = ext._limits_rect(
        [Point2f(0, 0), Point2f(2, 0)],
        [(0.0f0, 0.0f0), (0.0f0, 0.0f0)],
        Float32[0.5, 0.5],
        none,
        (400, 300),
    )
    @test Makie.origin(rect)[1] ≈ -0.5 atol = 1.0f-4
    @test Makie.widths(rect)[1] ≈ 3 atol = 1.0f-4

    # A lone node still gets a rectangle of positive size.
    rect = ext._limits_rect(
        [Point2f(1, 1)],
        [(20.0f0, 20.0f0)],
        zeros(Float32, 1),
        none,
        (400, 300),
    )
    @test all(>(0), Makie.widths(rect))
end

@testitem "Makie.plot: arrow_fill defaults to edge color and accepts hollow arrowheads" tags =
    [:unit, :plot] begin
    using Makie
    using NetworkLayout

    dag = DAG(directed(:A, :B))
    fig_default = Makie.plot(dag; layout = :stress)
    @test fig_default isa Makie.FigureAxisPlot

    fig_hollow = Makie.plot(dag; layout = :stress, arrow_fill = :transparent)
    @test fig_hollow isa Makie.FigureAxisPlot

    fig_dict = Makie.plot(
        dag;
        layout = :stress,
        edge_color = :steelblue,
        arrow_fill = Dict((:A, :B) => :transparent, :default => nothing),
    )
    @test fig_dict isa Makie.FigureAxisPlot
end

@testitem "Makie.plot: NetworkLayout output with far-flung isolated nodes doesn't blow up figure size" tags =
    [:unit, :plot] begin
    using Makie
    using NetworkLayout

    # Isolated nodes are unconstrained under stress majorization and can end
    # up placed far from the connected component, making the raw layout's
    # coordinate scale wildly inconsistent with the connected component's
    # actual node spacing.
    g = DAG(directed(:A, :B), directed(:B, :C), directed(:A, :C), node(:ISO1), node(:ISO2))
    fig = Makie.plot(g; layout = :stress, layout_kwargs = (; seed = 1))
    @test fig isa Makie.FigureAxisPlot
    w, h = Makie.widths(fig.figure.scene.viewport[])
    @test (w, h) == (600, 450)
end

@testitem "Makie.plot: outer_margin and title_gap keywords" tags = [:unit, :plot] begin
    using Makie
    using NetworkLayout

    dag = DAG(directed(:A, :B))
    fig = Makie.plot(dag; layout = :stress, outer_margin = 30, title_gap = 10.0)
    @test fig isa Makie.FigureAxisPlot

    fig_title = Makie.plot(dag; layout = :stress, title = "Stretched", title_gap = 12.0)
    @test fig_title isa Makie.FigureAxisPlot
end

@testitem "Makie.plot: node shapes render, and unknown shapes error" tags = [:unit, :plot] begin
    using Makie
    using NetworkLayout

    dag = DAG(directed(:A, :B), directed(:B, :C))

    for shape in (:circle, :square)
        @test Makie.plot(dag; layout = :stress, node_shape = shape) isa Makie.FigureAxisPlot
    end

    fig = Makie.plot(
        dag;
        layout = :stress,
        node_shape = Dict(:A => :square, :default => :circle),
    )
    @test fig isa Makie.FigureAxisPlot

    @test_throws ErrorException Makie.plot(dag; layout = :stress, node_shape = :hexagon)
end

@testitem "MakieExt: node boundary geometry per shape" tags = [:unit, :plot] begin
    using Makie
    using Makie: Point2f

    ext = Base.get_extension(CausalStructures, :MakieExt)
    right = Point2f(1, 0)
    up = Point2f(0, 1)
    diag = Point2f(sqrt(0.5f0), sqrt(0.5f0))

    # Equal half-extents: a round node is a circle, a box is a square.
    circle = ext._NodeGeom(Point2f(0, 0), :circle, 2.0f0, 2.0f0)
    @test ext._boundary_distance(circle, right) ≈ 2.0f0
    @test ext._boundary_distance(circle, diag) ≈ 2.0f0
    @test ext._circumradius(circle) ≈ 2.0f0

    square = ext._NodeGeom(Point2f(0, 0), :square, 2.0f0, 2.0f0)
    @test ext._boundary_distance(square, right) ≈ 2.0f0
    @test ext._boundary_distance(square, diag) ≈ 2.0f0 * sqrt(2.0f0)

    # A box reaches further at its corner than along its sides.
    rect = ext._NodeGeom(Point2f(0, 0), :square, 3.0f0, 1.0f0)
    @test ext._boundary_distance(rect, right) ≈ 3.0f0
    @test ext._boundary_distance(rect, up) ≈ 1.0f0
    @test ext._boundary_distance(rect, diag) ≈ sqrt(2.0f0)
    @test ext._circumradius(rect) ≈ sqrt(10.0f0)

    ellipse = ext._NodeGeom(Point2f(0, 0), :circle, 3.0f0, 1.0f0)
    @test ext._boundary_distance(ellipse, right) ≈ 3.0f0
    @test ext._boundary_distance(ellipse, up) ≈ 1.0f0
    @test ext._circumradius(ellipse) ≈ 3.0f0

    # `_radial_fraction` crosses 1 exactly at the boundary, whatever the shape.
    @test ext._radial_fraction(rect, Point2f(3, 0)) ≈ 1.0f0
    @test ext._radial_fraction(rect, Point2f(1.5, 0)) ≈ 0.5f0
    @test ext._radial_fraction(rect, Point2f(6, 0)) ≈ 2.0f0
    @test ext._radial_fraction(ellipse, Point2f(0, 1)) ≈ 1.0f0

    # Inflating grows the outline by `pad` on every side.
    @test ext._boundary_distance(ext._inflate(rect, 0.5f0), up) ≈ 1.5f0
end

@testitem "Makie.plot: custom and multi-line labels" tags = [:unit, :plot] begin
    using Makie
    using NetworkLayout

    ext = Base.get_extension(CausalStructures, :MakieExt)

    # A two-line label is taller than the same text on one line.
    h1 = ext._text_fit_pixel_size("Exposure", :square, 14.0f0, :regular, 4.0f0)[2]
    h2 =
        ext._text_fit_pixel_size("Exposure\nat baseline", :square, 14.0f0, :regular, 4.0f0)[2]
    @test h2 > h1

    dag = DAG(directed(:A0, :L1), directed(:L1, :Y))
    fig = Makie.plot(
        dag;
        layout = :stress,
        node_shape = :square,
        node_labels = Dict(:A0 => "Treatment\nat baseline", :L1 => "Confounder"),
    )
    @test fig isa Makie.FigureAxisPlot

    # Nodes with no entry keep their own name; :default covers the rest.
    fig_default = Makie.plot(dag; layout = :stress, node_labels = Dict(:default => "?"))
    @test fig_default isa Makie.FigureAxisPlot
end

@testitem "Makie.plot: node_linestyle draws a dashed border" tags = [:unit, :plot] begin
    using Makie
    using NetworkLayout

    dag = DAG(directed(:U, :X), directed(:U, :Y), directed(:X, :Y))
    @test Makie.plot(dag; layout = :stress, node_linestyle = :dash) isa Makie.FigureAxisPlot
    fig = Makie.plot(
        dag;
        layout = :stress,
        node_linestyle = Dict(:U => :dash),
        node_shape = Dict(:U => :square, :default => :circle),
    )
    @test fig isa Makie.FigureAxisPlot
end

@testitem "Makie.plot: edge_linestyle draws a dashed line" tags = [:unit, :plot] begin
    using Makie
    using NetworkLayout

    admg = ADMG("X --> Y, X <-> Z, Z --> Y")
    @test Makie.plot(admg; layout = :stress, edge_linestyle = :dash) isa
          Makie.FigureAxisPlot
    fig = Makie.plot(
        admg;
        layout = :stress,
        edge_linestyle = Dict(:bidirected => :dash, :default => nothing),
    )
    @test fig isa Makie.FigureAxisPlot
end

@testitem "Makie.plot: layout accepts positions keyed by node name" tags = [:unit, :plot] begin
    using Makie
    using NetworkLayout

    dag = DAG(directed(:A, :B), directed(:B, :C))
    fig =
        Makie.plot(dag; layout = Dict(:A => (0.0, 0.0), :B => (1.0, 0.0), :C => (2.0, 1.0)))
    @test fig isa Makie.FigureAxisPlot

    @test_throws ErrorException Makie.plot(dag; layout = Dict(:A => (0.0, 0.0)))
end

@testitem "Makie.plot: edges clip to non-circular node outlines" tags = [:unit, :plot] begin
    using Makie
    using NetworkLayout

    # The routed A --> C curve has to clip against B's box, not a circle.
    g = DAG(directed(:A, :C), node(:B))
    fig = Makie.plot(g; layout = [(0.0, 0.0), (1.0, 0.0), (2.0, 0.0)], node_shape = :square)
    @test fig isa Makie.FigureAxisPlot

    admg = ADMG(directed(:X, :Y), bidirected(:X, :Y))
    @test Makie.plot(admg; layout = :stress, node_shape = :square) isa Makie.FigureAxisPlot
end

@testitem "MakieExt: curvature bows an edge, signed relative to src --> dst" tags =
    [:unit, :plot] begin
    using Makie

    ext = Base.get_extension(CausalStructures, :MakieExt)
    P = Makie.Point2f
    p0, p2 = P(0, 0), P(2, 0)
    g_from = ext._NodeGeom(p0, :circle, 0.1f0, 0.1f0)
    g_to = ext._NodeGeom(p2, :circle, 0.1f0, 0.1f0)

    left = ext._bowed_edge_path(p0, p2, g_from, g_to, 0.3f0)
    right = ext._bowed_edge_path(p0, p2, g_from, g_to, -0.3f0)

    # Chord runs along +x, so "left" is +y and the two bows mirror each other.
    mid_left = left[length(left)÷2][2]
    mid_right = right[length(right)÷2][2]
    @test mid_left > 0
    @test mid_right < 0
    @test mid_left ≈ -mid_right

    # A larger magnitude bows further from the chord.
    gentle = ext._bowed_edge_path(p0, p2, g_from, g_to, 0.1f0)
    @test gentle[length(gentle)÷2][2] < mid_left
end

@testitem "Makie.plot: curvature accepts a scalar and a Dict" tags = [:unit, :plot] begin
    using Makie
    using NetworkLayout

    admg = ADMG(directed(:X, :Y), bidirected(:X, :Z), directed(:Z, :Y))

    @test Makie.plot(admg; layout = :stress, curvature = 0.3) isa Makie.FigureAxisPlot
    @test Makie.plot(admg; layout = :stress, curvature = Dict(:bidirected => 0.3)) isa
          Makie.FigureAxisPlot
    @test Makie.plot(
        admg;
        layout = :stress,
        curvature = Dict((:X, :Y) => -0.4, :default => 0.0),
    ) isa Makie.FigureAxisPlot
end

@testitem "Makie.plot: explicit curvature is not overridden by routing or fanning" tags =
    [:unit, :plot] begin
    using Makie
    using NetworkLayout

    ext = Base.get_extension(CausalStructures, :MakieExt)

    # B sits on the straight A--C chord, so A --> C would normally be routed
    # around it; an explicit curvature takes precedence instead.
    g = DAG(directed(:A, :C), node(:B))
    positions = [(0.0, 0.0), (1.0, 0.0), (2.0, 0.0)]
    @test Makie.plot(g; layout = positions, curvature = 0.3) isa Makie.FigureAxisPlot

    # Routing bends away from the obstacle; asking for the opposite sign gets
    # the opposite side, which only holds if curvature wins.
    P = Makie.Point2f
    p0, p2 = P(0, 0), P(2, 0)
    geom(p) = ext._NodeGeom(p, :circle, 0.1f0, 0.1f0)
    obstacles = [(P(1, 0.05), 0.1f0)]
    routed = ext._route_edge_path(p0, p2, geom(p0), geom(p2), obstacles, 0.05f0)
    bowed = ext._bowed_edge_path(p0, p2, geom(p0), geom(p2), 0.3f0)
    @test routed[length(routed)÷2][2] < 0
    @test bowed[length(bowed)÷2][2] > 0
end

@testitem "MakieExt: _clip_edge_path clips a polyline to node boundaries" tags =
    [:unit, :plot] begin
    using Makie

    ext = Base.get_extension(CausalStructures, :MakieExt)
    P = Makie.Point2f
    geom(p) = ext._NodeGeom(p, :circle, 0.1f0, 0.1f0)

    # A bent 3-point path from src center to dst center: clipped to just
    # past each node's boundary, the bend point itself is kept as-is.
    pts = P[P(0, 0), P(1, 1), P(2, 0)]
    clipped = ext._clip_edge_path(pts, geom(pts[1]), geom(pts[end]))
    @test clipped !== nothing
    @test length(clipped) == 3
    @test clipped[2] == pts[2]
    @test clipped[1] != pts[1] && clipped[end] != pts[end] # pulled in from the centers

    # A path with fewer than 2 points, or one that never actually leaves the
    # source node's boundary, can't be clipped: `nothing` signals "fall back".
    @test ext._clip_edge_path(P[P(0, 0)], geom(P(0, 0)), geom(P(2, 0))) === nothing
    tiny = P[P(0, 0), P(0.01, 0)]
    @test ext._clip_edge_path(tiny, geom(P(0, 0)), geom(P(2, 0))) === nothing
end

@testitem "Makie.plot: edge_paths overrides an edge's drawn route" tags = [:unit, :plot] begin
    using Makie

    ext = Base.get_extension(CausalStructures, :MakieExt)

    # B sits on the straight A--C chord, so A --> C would normally be routed
    # around it; edge_paths takes precedence over both routing and curvature.
    g = DAG(directed(:A, :C), node(:B))
    positions = [(0.0, 0.0), (1.0, 0.0), (2.0, 0.0)]
    custom = [(0.0, 0.0), (1.0, -0.6), (2.0, 0.0)]

    @test Makie.plot(g; layout = positions, edge_paths = Dict((:A, :C) => custom)) isa
          Makie.FigureAxisPlot
    @test Makie.plot(
        g;
        layout = positions,
        curvature = 0.3,
        edge_paths = Dict((:A, :C) => custom),
    ) isa Makie.FigureAxisPlot

    # Same precedence check as for curvature, but directly on the geometry:
    # the auto-router bends away from B (below the chord); the override
    # explicitly bends the other way and must win.
    routed = ext._route_edge_path(
        Makie.Point2f(0, 0),
        Makie.Point2f(2, 0),
        ext._NodeGeom(Makie.Point2f(0, 0), :circle, 0.1f0, 0.1f0),
        ext._NodeGeom(Makie.Point2f(2, 0), :circle, 0.1f0, 0.1f0),
        [(Makie.Point2f(1, 0.05), 0.1f0)],
        0.05f0,
    )
    @test routed[length(routed)÷2][2] < 0

    e = only(g.edges)
    overridden = ext._edge_path(
        e,
        ext._NodeGeom(Makie.Point2f(0, 0), :circle, 0.1f0, 0.1f0),
        ext._NodeGeom(Makie.Point2f(2, 0), :circle, 0.1f0, 0.1f0),
        [(Makie.Point2f(1, 0.05), 0.1f0)],
        0.0f0,
        nothing,
        0.015,
        Makie.Point2f[Makie.Point2f(0, 0), Makie.Point2f(1, -0.6), Makie.Point2f(2, 0)],
    )
    @test overridden[2][2] < 0 # follows the override's own bend, not the router's
end

@testitem "Makie.plot: edge_paths falls back for edges with no override, or a degenerate one" tags =
    [:unit, :plot] begin
    using Makie

    # Only A --> C gets an override; B --> C still uses normal routing.
    g = DAG(directed(:A, :C), directed(:B, :C))
    fig = Makie.plot(
        g;
        layout = [(0.0, 0.0), (0.0, 2.0), (2.0, 1.0)],
        edge_paths = Dict((:A, :C) => [(0.0, 0.0), (2.0, 1.0)]),
    )
    @test fig isa Makie.FigureAxisPlot

    # An override that never clears the node boundary is degenerate and
    # falls back too, rather than erroring.
    dag = DAG(directed(:A, :B))
    fig2 = Makie.plot(
        dag;
        layout = [(0.0, 0.0), (2.0, 0.0)],
        edge_paths = Dict((:A, :B) => [(0.0, 0.0), (0.001, 0.0)]),
    )
    @test fig2 isa Makie.FigureAxisPlot
end

@testitem "MakieExt: a CausalEdge key names one exact edge" tags = [:unit, :plot] begin
    using Makie

    ext = Base.get_extension(CausalStructures, :MakieExt)

    e_dir = CausalStructures.directed(:X, :Y)
    e_bi = CausalStructures.bidirected(:X, :Y)

    # The two edges of an ADMG's shared pair, told apart.
    val = Dict(e_bi => :crimson, :default => :steelblue)
    @test ext._resolve_edge(val, e_bi, :fallback) == :crimson
    @test ext._resolve_edge(val, e_dir, :fallback) == :steelblue

    # Either spelling of a symmetric edge is the same key.
    @test ext._resolve_edge(Dict(CausalStructures.bidirected(:Y, :X) => :red), e_bi, :f) ==
          :red

    # Antiparallel directed edges are separable too.
    val = Dict(e_dir => :red, CausalStructures.directed(:Y, :X) => :blue)
    @test ext._resolve_edge(val, e_dir, :fallback) == :red
    @test ext._resolve_edge(val, CausalStructures.directed(:Y, :X), :fallback) == :blue

    # An exact edge outranks the pair and the type.
    val = Dict(e_bi => :crimson, (:X, :Y) => :red, :bidirected => :navy)
    @test ext._resolve_edge(val, e_bi, :fallback) == :crimson
end

@testitem "MakieExt: a tuple edge key names an unordered node pair" tags = [:unit, :plot] begin
    using Makie

    ext = Base.get_extension(CausalStructures, :MakieExt)
    e_ax = CausalStructures.directed(:A, :X)

    # Either spelling of the pair picks out the edge...
    @test ext._resolve_edge(Dict((:A, :X) => :red), e_ax, :fallback) == :red
    @test ext._resolve_edge(Dict((:X, :A) => :red), e_ax, :fallback) == :red

    # ...and so does either spelling of a symmetric edge, whose endpoints are
    # canonicalized on construction.
    e_xz = CausalStructures.bidirected(:Z, :X)
    @test ext._resolve_edge(Dict((:X, :Z) => :red), e_xz, :fallback) == :red
    @test ext._resolve_edge(Dict((:Z, :X) => :red), e_xz, :fallback) == :red

    # A tuple names a node pair, so where two edges share one it resolves for
    # both; a CausalEdge key is what tells an ADMG's X --> Y and X <-> Y apart.
    val = Dict((:X, :Y) => :red)
    @test ext._resolve_edge(val, CausalStructures.directed(:X, :Y), :fallback) == :red
    @test ext._resolve_edge(val, CausalStructures.bidirected(:X, :Y), :fallback) == :red

    # A tuple still outranks the type and the default.
    val = Dict((:A, :X) => :blue, :directed => :red, :default => :black)
    @test ext._resolve_edge(val, e_ax, :fallback) == :blue
end

@testitem "MakieExt: an open circle mark clears a square node's side and corner" tags =
    [:unit, :plot] begin
    using Makie

    ext = Base.get_extension(CausalStructures, :MakieExt)
    P = Makie.Point2f
    r = 4.0f0

    # Head-on into a circle node, the circle sits one radius past the tip.
    circ = ext._NodeGeom(P(0, 0), :circle, 10.0f0, 10.0f0)
    c = ext._circle_center(circ, P(10, 0), P(1, 0), r)
    @test c ≈ P(10 + r, 0) atol = 1.0f-3

    # A square, left at a slant through its bottom side and through a corner:
    # one radius past the tip would cut into it, so the circle sits further
    # out, just clear.
    sq = ext._NodeGeom(P(0, 0), :square, 10.0f0, 10.0f0)
    for dir in (ext._unit(P(0.4, -1)), ext._unit(P(1, -0.8)))
        tip = dir * ext._boundary_distance(sq, dir)
        @test ext._shape_distance(sq, tip + r * dir) < r
        center = ext._circle_center(sq, tip, dir, r)
        @test ext._shape_distance(sq, center) ≈ r atol = 1.0f-3
    end

    # The shaft starts on the circle's far side, so none of it shows between
    # the circle and its node.
    e = CausalStructures.UNKNOWN("S o-> T").edges[1]
    dir = ext._unit(P(1, -0.8))
    tip = dir * ext._boundary_distance(sq, dir)
    path = [tip, tip + 100.0f0 * dir]
    g_dst = ext._NodeGeom(path[2] + 10.0f0 * dir, :circle, 10.0f0, 10.0f0)
    s = (; color = :black, fill = :black, linewidth = 1.0f0, linestyle = nothing)
    prims = ext._push_edge!(ext._Prim[], e, path, sq, g_dst, 5.0f0, r, s)
    shaft = only(p.arg for p in prims if p.kind === :lines)
    center = ext._circle_center(sq, tip, dir, r)
    @test ext._norm2(shaft[1] - center) ≈ r atol = 1.0f-3
end

@testitem "MakieExt: _fit_dashes ends a dashed edge on a whole dash" tags = [:unit, :plot] begin
    using Makie

    ext = Base.get_extension(CausalStructures, :MakieExt)
    P = Makie.Point2f
    lw = 2.0f0

    @test ext._fit_dashes(nothing, [P(0, 0), P(100, 0)], lw) === nothing
    @test ext._fit_dashes(:solid, [P(0, 0), P(100, 0)], lw) === :solid

    # Whatever the length, the fitted pattern spans it in whole periods plus a
    # closing dash, and keeps close to the original period.
    period0 = Makie.convert_attribute(:dash, Makie.key"linestyle"()).value[end]
    for len in (7.0f0, 50.0f0, 123.4f0, 500.0f0)
        pts = [P(0, 0), P(len / 2, 0), P(len / 2, len / 2)]  # arc length `len`
        v = ext._fit_dashes(:dash, pts, lw).value
        dash, period = v[2], v[end]
        n = (len / lw - dash) / period
        @test n ≈ round(n) atol = 1.0f-3
        # Even a short edge keeps a gap, so it never looks solid.
        @test round(n) >= 1
        len >= 50 && @test 0.7 < period / period0 < 1.4
    end
end

@testitem "MakieExt: a vector or set key styles a group of nodes or edges" tags =
    [:unit, :plot] begin
    using Makie

    ext = Base.get_extension(CausalStructures, :MakieExt)

    # Nodes: a group applies to each member; a node's own key outranks it.
    val = Dict([:X, :Y] => :gold, :Y => :red, :default => :white)
    @test ext._resolve_node(val, :X, :fallback) == :gold
    @test ext._resolve_node(val, :Y, :fallback) == :red
    @test ext._resolve_node(val, :Z, :fallback) == :white
    @test ext._resolve_node(Dict(Set([:X, :Y]) => :gold), :Y, :fallback) == :gold
    @test ext._resolve_node(Dict([:X] => :gold), :Z, :fallback) == :fallback
    # A group may set `nothing`, e.g. to size its nodes to their labels.
    @test ext._resolve_node(Dict([:X] => nothing), :X, 0.1) === nothing

    # Overlapping groups must agree.
    @test ext._resolve_node(Dict([:X, :Y] => :gold, [:Y, :Z] => :gold), :Y, :f) == :gold
    @test_throws ArgumentError ext._resolve_node(
        Dict([:X, :Y] => :gold, [:Y, :Z] => :red),
        :Y,
        :f,
    )

    # Edges: groups of pairs (either order), exact edges, or edge types.
    e_ax = CausalStructures.directed(:A, :X)
    e_xy = CausalStructures.directed(:X, :Y)
    e_bi = CausalStructures.bidirected(:X, :Y)
    val = Dict([(:A, :X), (:Y, :X)] => :red, :default => :black)
    @test ext._resolve_edge(val, e_ax, :f) == :red
    @test ext._resolve_edge(val, e_xy, :f) == :red
    @test ext._resolve_edge(val, CausalStructures.directed(:A, :Y), :f) == :black
    @test ext._resolve_edge(Dict([e_bi] => :red), e_bi, :f) == :red
    @test ext._resolve_edge(Dict([e_bi] => :red), e_xy, :f) == :f
    val = Dict([:directed, :bidirected] => :navy)
    @test ext._resolve_edge(val, e_bi, :f) == :navy
    @test ext._resolve_edge(val, CausalStructures.undirected(:X, :Y), :f) == :f

    # A group sits at its members' level: a pair group outranks a type key, and
    # an exact edge outranks a pair group.
    val = Dict([(:X, :Y)] => :red, :directed => :blue)
    @test ext._resolve_edge(val, e_xy, :f) == :red
    val = Dict(e_xy => :green, [(:X, :Y)] => :red)
    @test ext._resolve_edge(val, e_xy, :f) == :green

    # And end to end through the recipe.
    dag = DAG("A --> X, X --> Y")
    fig = Makie.plot(
        dag;
        node_color = Dict([:X, :Y] => :gold),
        edge_color = Dict([(:A, :X), (:X, :Y)] => :red),
    )
    @test fig isa Makie.FigureAxisPlot
end

@testitem "Makie.plot: plottype routes CausalGraph to CausalGraphPlot" tags = [:unit, :plot] begin
    using Makie

    ext = Base.get_extension(CausalStructures, :MakieExt)
    dag = DAG(directed(:A, :B))
    @test Makie.plottype(dag) === ext.CausalGraphPlot
end

@testitem "Makie.plot: resizing the figure keeps nodes their pixel size" tags =
    [:unit, :plot] begin
    using Makie
    using NetworkLayout

    dag = DAG(directed(:A, :B), directed(:B, :C))
    fig, ax, plt = Makie.plot(dag; layout = [(0.0, 0.0), (1.0, 0.0), (2.0, 0.0)])
    children = copy(plt.plots)

    # Node bodies are drawn after all edges (2 edges * (line + arrowhead) = 4,
    # so plots 5/7/9 are node A/B/C's outline, each followed by its label).
    width(pts) = -(reverse(extrema(first.(pts)))...)
    node_width() = width(plt.plots[5][1][])
    center(i) = sum(extrema(first.(plt.plots[i][1][]))) / 2
    w_before, gap_before = node_width(), center(7) - center(5)

    # A bigger canvas spreads the nodes further apart, but they keep their
    # size - from the resize alone, with no attribute touched, and by updating
    # the existing children rather than replacing them.
    resize!(fig.scene, 1200, 900)
    @test node_width() ≈ w_before
    @test center(7) - center(5) > 1.5 * gap_before
    @test all(plt.plots .=== children)
end

@testitem "Makie.plot: nodes keep their size and shape when zooming or in a stretched Axis" tags =
    [:unit, :plot] begin
    using Makie

    dag = DAG(directed(:A, :B))
    width(pts, d) = -(reverse(extrema(p[d] for p in pts))...)

    # Zooming in spreads the nodes apart without enlarging them.
    fig, ax, plt = Makie.plot(dag; layout = [(0.0, 0.0), (2.0, 0.0)])
    w = width(plt.plots[3][1][], 1)
    Makie.limits!(ax, 0.5, 1.5, -0.5, 0.5)
    @test width(plt.plots[3][1][], 1) ≈ w

    # In an Axis whose x and y scales differ (no `DataAspect`), circles stay
    # round, since they are drawn in pixels.
    fig = Makie.Figure(; size = (900, 300))
    ax = Makie.Axis(fig[1, 1])
    plt = Makie.plot!(ax, dag; layout = [(0.0, 0.0), (2.0, 1.0)])
    Makie.reset_limits!(ax)
    outline = plt.plots[3][1][]
    @test width(outline, 1) ≈ width(outline, 2) rtol = 1.0e-3
end

@testitem "Makie.plot!: composes into a caller-built Figure alongside another panel" tags =
    [:unit, :plot] begin
    using Makie
    using NetworkLayout

    dag = DAG(directed(:A, :B), directed(:B, :C))
    admg = ADMG(directed(:X, :Y), bidirected(:X, :Y))

    ext = Base.get_extension(CausalStructures, :MakieExt)
    fig = Makie.Figure()
    ax1 = Makie.Axis(fig[1, 1]; aspect = Makie.DataAspect())
    ax2 = Makie.Axis(fig[1, 2]; aspect = Makie.DataAspect())
    plt1 = Makie.plot!(ax1, dag; layout = :stress)
    plt2 = Makie.plot!(ax2, admg; layout = :stress, node_color = :salmon)

    @test plt1 isa ext.CausalGraphPlot
    @test plt2 isa ext.CausalGraphPlot
    # Each panel drew its own nodes/edges into the same Figure, independently.
    @test !isempty(plt1.plots)
    @test !isempty(plt2.plots)
end

@testitem "Makie.plot: changing an attribute after the fact redraws in place" tags =
    [:unit, :plot] begin
    using Makie
    using NetworkLayout

    dag = DAG(directed(:A, :B), directed(:B, :C))
    fig, ax, plt = Makie.plot(dag; layout = :stress)
    children = copy(plt.plots)
    positions = plt.node_positions[]

    # A style change updates the existing child plots in place, rather than
    # erroring or accumulating orphaned ones, and doesn't rerun the layout.
    plt.node_color[] = :red
    @test all(plt.plots .=== children)
    @test Makie.to_color(plt.plots[5].color[]) == Makie.to_color(:red)
    @test plt.node_positions[] === positions

    plt.curvature[] = 0.3
    @test all(plt.plots .=== children)

    plt.node_labels[] = Dict(:A => "Treated")
    @test all(plt.plots .=== children)
    @test only(plt.plots[6].text[]) == "Treated"

    # Dashing a border adds a child plot per node, so the children are
    # replaced, still in drawing order.
    plt.node_linestyle[] = :dash
    @test length(plt.plots) == length(children) + 3
    @test plt.plots[end] isa Makie.Text

    # A layout change does rerun the layout.
    plt.layout[] = [(0.0, 0.0), (1.0, 0.0), (2.0, 0.0)]
    @test plt.node_positions[] !== positions
end

@testitem "Makie.plot: layout_kwargs forwards extra keywords to the layout algorithm" tags =
    [:unit, :plot] begin
    using Makie
    using NetworkLayout

    dag = DAG(directed(:A, :B), directed(:B, :C))
    result = Makie.plot(dag; layout = :spring, layout_kwargs = (; seed = 1))
    @test result isa Makie.FigureAxisPlot

    # plot! (composability path) accepts it the same way.
    fig2 = Makie.Figure()
    ax2 = Makie.Axis(fig2[1, 1]; aspect = Makie.DataAspect())
    plt2 = Makie.plot!(
        ax2,
        dag;
        layout = :spring,
        layout_kwargs = (; seed = 1, iterations = 50),
    )
    @test !isempty(plt2.plots)
end

@testitem "Makie.plot: edge_paths merges with (rather than replaces) auto-routed paths" tags =
    [:unit, :plot] begin
    using Makie
    using Sugiyama

    # `layout = :sugiyama` auto-computes a routed path for every edge; an
    # `edge_paths` override for just one edge must not make the others fall
    # back to plain obstacle-avoidance routing.
    dag = DAG(directed(:A, :B), directed(:A, :C), directed(:B, :C))
    result = Makie.plot(
        dag;
        layout = :sugiyama,
        edge_paths = Dict((:A, :B) => [(0.0, 0.0), (0.5, 1.0), (1.0, 0.0)]),
    )
    @test result isa Makie.FigureAxisPlot
end

@testitem "Makie.plot: edge_labels draws a text plot per labelled edge" tags =
    [:unit, :plot] begin
    using Makie
    using NetworkLayout

    dag = DAG(directed(:A, :B), directed(:B, :C))
    fig, ax, plt_none = Makie.plot(dag; layout = :stress)
    n_unlabelled = length(plt_none.plots)

    # A scalar edge_labels value applies to every edge: 2 extra text plots.
    fig2, ax2, plt_all = Makie.plot(dag; layout = :stress, edge_labels = "e")
    @test length(plt_all.plots) == n_unlabelled + 2

    # A Dict labels only the edges it names.
    fig3, ax3, plt_one =
        Makie.plot(dag; layout = :stress, edge_labels = Dict((:A, :B) => "direct"))
    @test length(plt_one.plots) == n_unlabelled + 1

    # edge_label_color/edge_label_fontsize/edge_label_font accept scalars and Dicts too.
    fig4 = Makie.plot(
        dag;
        layout = :stress,
        edge_labels = "e",
        edge_label_color = Dict((:A, :B) => :red, :default => :black),
        edge_label_fontsize = 10.0,
        edge_label_font = :bold,
    )
    @test fig4 isa Makie.FigureAxisPlot
end

@testitem "Makie.plot: edge_label_shift/edge_label_distance move the label along/off the edge" tags =
    [:unit, :plot] begin
    using Makie

    # A straight horizontal A --> B edge: the edge label Text plot is
    # plots[3] (Lines, arrowhead Poly, Text), and its perpendicular offset is
    # a pure y-shift while its along-edge position is a pure x-shift.
    dag = DAG(directed(:A, :B))
    label_pos(; kwargs...) =
        Makie.plot(dag; layout = [(0.0, 0.0), (2.0, 0.0)], edge_labels = "e", kwargs...).plot.plots[3][1][][1]

    # Higher edge_label_shift moves the label further toward the destination.
    x_early = label_pos(; edge_label_shift = 0.25)[1]
    x_late = label_pos(; edge_label_shift = 0.75)[1]
    @test x_late > x_early

    # edge_label_shift outside [0, 1] is rejected; the endpoints themselves
    # are fine.
    @test label_pos(; edge_label_shift = 0.0)[1] < label_pos(; edge_label_shift = 1.0)[1]
    @test_throws ArgumentError label_pos(; edge_label_shift = -1.0)
    @test_throws ArgumentError label_pos(; edge_label_shift = Dict((:A, :B) => 2.0))

    # A larger edge_label_distance pushes the label further from the
    # (horizontal) line, by that many pixels.
    function offset(; kwargs...)
        plots =
            Makie.plot(dag; layout = [(0.0, 0.0), (2.0, 0.0)], edge_labels = "e", kwargs...).plot.plots
        return abs(plots[3][1][][1][2] - plots[1][1][][1][2])
    end
    @test offset(; edge_label_distance = 5.0) ≈ 5
    @test offset(; edge_label_distance = 50.0) ≈ 50

    # With edge_label_distance left as `nothing` (the default), the gap
    # scales with edge_label_fontsize instead of staying fixed.
    @test offset(; edge_label_fontsize = 40.0) > offset(; edge_label_fontsize = 8.0)

    # Both accept a per-edge Dict too.
    fig = Makie.plot(
        dag;
        layout = [(0.0, 0.0), (2.0, 0.0)],
        edge_labels = "e",
        edge_label_shift = Dict((:A, :B) => 0.75, :default => 0.5),
        edge_label_distance = Dict((:A, :B) => 20.0, :default => 10.0),
    )
    @test fig isa Makie.FigureAxisPlot
end

@testsnippet MakieEdgeEnds begin
    using Makie

    # For a plot of `dag`'s A --> B laid out left to right: how far (pixels)
    # the shaft starts from A's center, and how far its end and the
    # arrowhead's tip stop short of B's center. Measured from the nodes, these
    # don't depend on the scale the Axis limits happen to give. `unit` is the
    # pixels in one unit of `node_radius`, `arrow_size`, and `circle_size`:
    # half the layout's width.
    function edge_ends(dag; kwargs...)
        plt = Makie.plot(dag; layout = [(0.0, 0.0), (2.0, 0.0)], kwargs...).plot
        a, b = plt.anchor_pixels[][1:2]
        shaft = plt.plots[1][1][]
        tip = plt.plots[2][1][][1]
        return (;
            start = shaft[1][1] - a[1],
            shaft_end = b[1] - shaft[end][1],
            tip = b[1] - tip[1],
            unit = (b[1] - a[1]) / 2,
        )
    end
end

@testitem "Makie.plot: a thick node border is drawn outside the node, clear of edges" tags =
    [:unit, :plot] setup = [MakieEdgeEnds] begin
    using Makie

    dag = DAG(directed(:A, :B))
    edge_plots(; kwargs...) =
        Makie.plot(dag; layout = [(0.0, 0.0), (2.0, 0.0)], kwargs...).plot.plots
    ends(; kwargs...) = edge_ends(dag; kwargs...)

    # The border is drawn outside the node and edges stop at its outer edge,
    # so a thicker border moves both edge ends outward, the arrowhead
    # included, by the extra width (18 px).
    @test ends(; node_strokewidth = 20.0).start ≈ ends().start + 18 atol = 1.0e-3
    @test ends(; node_strokewidth = 20.0).tip ≈ ends().tip + 18 atol = 1.0e-3

    # Only the border of the node at that end counts.
    @test ends(; node_strokewidth = Dict(:A => 20.0, :default => 2.0)).tip ≈ ends().tip
    @test ends(; node_strokewidth = Dict(:B => 20.0, :default => 2.0)).tip ≈
          ends(; node_strokewidth = 20.0).tip

    # `node_radius` is the space inside the border: the outline is drawn half
    # a stroke (10 px) further out.
    unit = ends(; node_radius = 0.2, node_strokewidth = 20.0).unit
    plots = edge_plots(; node_radius = 0.2, node_strokewidth = 20.0)
    nodes = [p for p in plots if p isa Makie.Poly && p.strokewidth[] == 20]
    xs = first.(nodes[1][1][])
    @test (maximum(xs) - minimum(xs)) / 2 ≈ 0.2 * unit + 10 rtol = 1e-3

    # The Axis limits leave room for the border's outer edge, a whole stroke
    # out: every node lies inside the Axis.
    fig, ax, plt =
        Makie.plot(dag; layout = [(0.0, 0.0), (2.0, 0.0)], node_strokewidth = 20.0)
    w, h = Makie.widths(ax.scene.viewport[])
    for p in plt.plots
        p isa Makie.Poly || continue
        for q in p[1][]
            @test 10 <= q[1] <= w - 10 && 10 <= q[2] <= h - 10
        end
    end
end

@testitem "Makie.plot: edge_gap pulls edge ends back from the node border" tags =
    [:unit, :plot] setup = [MakieEdgeEnds] begin
    using Makie

    dag = DAG(directed(:A, :B))
    edge_plots(; kwargs...) =
        Makie.plot(dag; layout = [(0.0, 0.0), (2.0, 0.0)], kwargs...).plot.plots
    ends(; kwargs...) = edge_ends(dag; kwargs...)

    # In pixels, at both ends.
    @test ends(; edge_gap = 10.0).start ≈ ends().start + 10 atol = 1.0e-3
    @test ends(; edge_gap = 10.0).tip ≈ ends().tip + 10 atol = 1.0e-3

    # Resolves per edge like the other edge styling keywords.
    @test ends(; edge_gap = Dict((:A, :B) => 10.0, :default => 0.0)).start ≈
          ends(; edge_gap = 10.0).start

    # Negative gaps are rejected, including through a per-edge Dict.
    @test_throws ArgumentError edge_plots(; edge_gap = -10.0)
    @test_throws ArgumentError edge_plots(; edge_gap = Dict((:A, :B) => -1.0))

    # A gap too large to fit between the nodes drops the edge instead of
    # drawing it reversed; only the two nodes (Poly + Text each) remain.
    plots = edge_plots(; edge_gap = 10_000.0)
    @test length(plots) == 4
    @test all(p -> !(p isa Makie.Lines), plots)
end

@testitem "Makie.plot: arrow_size and circle_size resolve per edge" tags = [:unit, :plot] setup =
    [MakieEdgeEnds] begin
    using Makie

    # The shaft is trimmed back from the arrowhead's tip by its length.
    dag = DAG(directed(:A, :B))
    shaft_end(; kwargs...) = edge_ends(dag; kwargs...).shaft_end
    big = edge_ends(dag; arrow_size = 0.3)
    @test big.shaft_end ≈ big.tip + 0.3 * big.unit rtol = 1.0e-4
    @test big.shaft_end ≈ shaft_end(; arrow_size = 0.1) + 0.2 * big.unit rtol = 1.0e-4
    @test shaft_end(; arrow_size = Dict((:A, :B) => 0.3, :default => 0.1)) ≈
          shaft_end(; arrow_size = 0.3)
    @test shaft_end(; arrow_size = Dict(:bidirected => 0.3, :default => 0.1)) ≈
          shaft_end(; arrow_size = 0.1)

    g = UNKNOWN("A o-> B")
    fig = Makie.plot(
        g;
        layout = [(0.0, 0.0), (2.0, 0.0)],
        circle_size = Dict(partially_directed(:A, :B) => 0.05, :default => 0.1),
    )
    @test fig isa Makie.FigureAxisPlot
end

@testitem "Makie.plot: default arrow_size does not grow with label length" tags =
    [:unit, :plot] begin
    using Makie

    # A --> B with B labelled "X": plots[2] is the arrowhead at B and plots[5]
    # is B's outline. The default arrowhead length relative to B's radius must
    # not change when A gets a long label.
    dag = DAG(directed(:A, :B))
    function arrow_to_radius(labels)
        ps =
            Makie.plot(dag; layout = [(0.0, 0.0), (4.0, 0.0)], node_labels = labels).plot.plots
        head_xs = first.(ps[2][1][])
        node_xs = first.(ps[5][1][])
        return (maximum(head_xs) - minimum(head_xs)) /
               ((maximum(node_xs) - minimum(node_xs)) / 2)
    end

    @test arrow_to_radius(Dict(:A => "Long label", :B => "X")) ≈
          arrow_to_radius(Dict(:B => "X")) rtol = 1e-3
end

@testitem "Makie.plot: edge_label_rotation overrides the default follow-the-edge angle" tags =
    [:unit, :plot] begin
    using Makie

    # A vertical A --> B edge: the edge label Text plot is plots[3] (Lines,
    # arrowhead Poly, Text). Left at the default `nothing`, the label follows
    # the edge's own (vertical) angle; `edge_label_rotation` overrides it.
    dag = DAG(directed(:A, :B))
    rotation(; kwargs...) =
        Makie.plot(dag; layout = [(0.0, 0.0), (0.0, 2.0)], edge_labels = "e", kwargs...).plot.plots[3].rotation[]

    # `rotation` is stored as a Quaternion; compare against `to_rotation` of
    # the expected angle rather than a raw Float32.
    @test rotation() != Makie.to_rotation(0.0f0)
    @test rotation(; edge_label_rotation = 0.0) == Makie.to_rotation(0.0f0)

    # Accepts a per-edge Dict too.
    fig = Makie.plot(
        dag;
        layout = [(0.0, 0.0), (0.0, 2.0)],
        edge_labels = "e",
        edge_label_rotation = Dict((:A, :B) => 0.0, :default => nothing),
    )
    @test fig isa Makie.FigureAxisPlot
end

@testitem "MakieExt: _path_point_at_fraction interpolates along a polyline's arc length" tags =
    [:unit, :plot] begin
    using Makie

    ext = Base.get_extension(CausalStructures, :MakieExt)
    P = Makie.Point2f

    straight = P[P(0, 0), P(2, 0)]
    @test ext._path_point_at_fraction(straight, 0.0f0) == P(0, 0)
    @test ext._path_point_at_fraction(straight, 1.0f0) == P(2, 0)
    @test ext._path_point_at_fraction(straight, 0.5f0) == P(1, 0)

    # Arc length, not sample-index count: an uneven split still lands at the
    # true halfway point by distance.
    bent = P[P(0, 0), P(1, 0), P(1, 4)]
    @test ext._path_point_at_fraction(bent, 0.5f0) ≈ P(1, 1.5)
end

@testitem "MakieExt: _upright_angle follows the tangent but never lands upside down" tags =
    [:unit, :plot] begin
    using Makie

    ext = Base.get_extension(CausalStructures, :MakieExt)
    P = Makie.Point2f

    # Rightward and upward tangents pass straight through: 0 and pi/2.
    @test ext._upright_angle(P(1, 0)) ≈ 0.0f0
    @test ext._upright_angle(P(0, 1)) ≈ Float32(pi) / 2

    # A leftward tangent flips by pi, landing at 0 (upright) rather than pi
    # (upside down).
    @test ext._upright_angle(P(-1, 0)) ≈ 0.0f0

    # A down-and-left tangent (angle -3pi/4) flips to its upright mirror
    # (pi/4), not straight down.
    got = ext._upright_angle(P(-1, -1))
    @test got ≈ Float32(pi) / 4
end

@testitem "Makie.plot: per-node node_radius/node_padding size each node independently" tags =
    [:unit, :plot] begin
    using Makie

    # Two isolated nodes with equal-length labels: the plots are, per node,
    # its outline Poly then its label Text.
    g = DAG(node(:A), node(:B))
    positions = [(0.0, 0.0), (2.0, 0.0)]
    function widths(; kwargs...)
        plt = Makie.plot(g; layout = positions, kwargs...).plot
        width(pts) = -(reverse(extrema(p[1] for p in pts))...)
        # Pixels per unit of `node_radius`: half the layout's width.
        a, b = plt.anchor_pixels[][1:2]
        return width(plt.plots[1][1][]), width(plt.plots[3][1][]), (b[1] - a[1]) / 2
    end

    w_a, w_b, _ = widths()
    @test w_a ≈ w_b

    # A fixed radius for A only; B keeps fitting its label. With no border,
    # the outline is drawn at exactly that radius.
    w_a, w_b, unit = widths(; node_radius = Dict(:A => 0.5), node_strokewidth = 0.0)
    @test w_a ≈ unit rtol = 1e-3
    @test w_b < w_a

    # Extra padding for A only.
    w_a, w_b, _ = widths(; node_padding = Dict(:A => 30.0))
    @test w_a > w_b
end

@testitem "Makie.plot: a style Dict without :default falls back to the themed default" tags =
    [:unit, :plot] begin
    using Makie

    # Plots: edge Lines, arrowhead Poly, label Text, then node A's outline
    # Poly and label Text, then node B's.
    dag = DAG(directed(:A, :B))
    p(; kwargs...) = Makie.plot(
        dag;
        layout = [(0.0, 0.0), (2.0, 0.0)],
        edge_labels = "e",
        edge_color = Dict(:bidirected => :red),
        edge_label_color = Dict(:bidirected => :red),
        linewidth = Dict(:bidirected => 5.0),
        node_color = Dict(:B => :red),
        kwargs...,
    ).plot

    # Inherited attributes follow the general theme...
    Makie.with_theme(Makie.theme_black()) do
        plt = p()
        @test Makie.to_color(plt.plots[1].color[]) == Makie.to_color(:white)
        @test Makie.to_color(plt.plots[3].color[]) == Makie.to_color(:white)
    end

    # ...and every attribute follows a `CausalGraphPlot` theme entry.
    Makie.with_theme(;
        CausalGraphPlot = (; edge_color = :green, linewidth = 3.0, node_color = :blue),
    ) do
        plt = p()
        @test Makie.to_color(plt.plots[1].color[]) == Makie.to_color(:green)
        @test plt.plots[1].linewidth[] == 3.0
        @test Makie.to_color(plt.plots[4].color[]) == Makie.to_color(:blue)
        @test Makie.to_color(plt.plots[6].color[]) == Makie.to_color(:red)
    end

    # A theme entry that is itself a Dict falls back to the built-in default.
    Makie.with_theme(; CausalGraphPlot = (; linewidth = Dict(:bidirected => 4.0))) do
        @test p().plots[1].linewidth[] == 1.5
    end
end

@testitem "Makie.plot: stretch_to_fig_size also stretches user edge_paths" tags =
    [:unit, :plot] begin
    using Makie

    # An L-shaped A --> B route through the corner (B.x, A.y). Plots: edge
    # Lines, arrowhead Poly, then each node's outline Poly and label Text.
    dag = DAG(directed(:A, :B))
    plt = Makie.plot(
        dag;
        layout = [(0.0, 0.0), (10.0, 5.0)],
        edge_paths = Dict((:A, :B) => [(0.0, 0.0), (10.0, 0.0), (10.0, 5.0)]),
        stretch_to_fig_size = true,
    ).plot
    center(pts) = Makie.Point2f(
        sum(extrema(p[1] for p in pts)) / 2,
        sum(extrema(p[2] for p in pts)) / 2,
    )
    a = center(plt.plots[3][1][])
    b = center(plt.plots[5][1][])
    corner = Makie.Point2f(b[1], a[2])
    @test any(p -> isapprox(p, corner; atol = 1.0f-3), plt.plots[1][1][])
end

@testitem "Makie.plot: a reversed tuple key in edge_paths overrides an auto-routed path" tags =
    [:unit, :plot] begin
    using Makie

    ext = Base.get_extension(CausalStructures, :MakieExt)
    auto = Dict((:A, :B) => [(0.0, 0.0), (1.0, 1.0)], (:B, :C) => [(1.0, 1.0), (2.0, 0.0)])
    user = Dict((:B, :A) => [(1.0, 1.0), (0.0, 0.0)])
    merged = ext._merge_edge_paths(auto, user)
    @test !haskey(merged, (:A, :B))
    @test merged[(:B, :A)] == user[(:B, :A)]
    @test merged[(:B, :C)] == auto[(:B, :C)]
end

@testitem "Makie.plot: rejects out-of-range size and width values" tags = [:unit, :plot] begin
    using Makie

    dag = DAG(directed(:A, :B))
    p(; kwargs...) = Makie.plot(dag; layout = [(0.0, 0.0), (2.0, 0.0)], kwargs...)

    @test_throws ArgumentError p(; node_radius = 0.0)
    @test_throws ArgumentError p(; node_radius = Dict(:A => -0.1))
    @test_throws ArgumentError p(; node_padding = -1.0)
    @test_throws ArgumentError p(; node_strokewidth = Dict(:B => -1.0))
    @test_throws ArgumentError p(; linewidth = -1.0)
    @test_throws ArgumentError p(; arrow_size = -0.1)
    @test_throws ArgumentError p(; circle_size = Dict(:directed => -0.1))

    # Zero is a valid width/size.
    @test p(; linewidth = 0, node_strokewidth = 0, node_padding = 0) isa
          Makie.FigureAxisPlot
end
