@testitem "ExplicitImports" tags = [:explicit_imports] begin
    using ExplicitImports
    using Makie, NetworkLayout, Sugiyama

    @test check_no_implicit_imports(CausalStructures) === nothing
    @test check_all_explicit_imports_via_owners(CausalStructures) === nothing
    @test check_all_explicit_imports_are_public(CausalStructures) === nothing
    @test check_no_stale_explicit_imports(CausalStructures) === nothing
    # The plot recipe builds on Makie's compute graph, which Makie re-exports
    # from ComputePipeline without declaring it public.
    @test check_all_qualified_accesses_via_owners(
        CausalStructures;
        ignore = (:ComputePipeline, :add_constant!, :add_input!),
    ) === nothing

    # `validate` is self-qualified in `_build_graph` (core/defs.jl) to disambiguate
    # from the local `validate::Bool` keyword argument that shadows it.
    @test check_no_self_qualified_accesses(CausalStructures; ignore = (:validate,)) ===
          nothing

    # The plotting extensions necessarily reach into non-public recipe/theming
    # internals of Makie (e.g. `current_default_theme`, `text_bb`, `plottype`) and
    # into our own underscore-prefixed extension points (e.g. `_layout_impl`).
    #
    # `default_rng`, `get_extension`, `Iterators.reverse`, and `@constprop` were only
    # declared `public` (rather than merely exported) starting in Julia 1.11, so they
    # must stay ignored to keep this check passing on the LTS (1.10) release too.
    # `Binding` and `meta` are used to introspect docstrings (e.g. to check
    # whether a method has one) and are not declared `public` in `Base.Docs`.
    # `ComputePipeline`, `ResolveException`, `add_constant!`, `add_input!`, and
    # `apply_transform_and_model` are the compute-graph and bounding-box hooks the
    # plot recipe builds on, as Makie's own recipes do.
    ignore_names = (
        Symbol("@constprop"),
        :Arrow,
        :Automatic,
        :Binding,
        :Circle,
        :ComputePipeline,
        :FigureAxisPlot,
        :ResolveException,
        :Tail,
        :_default_layout_method,
        :_layout_edge_paths_impl,
        :_layout_impl,
        :add_constant!,
        :add_input!,
        :apply_transform_and_model,
        :automatic,
        :default_rng,
        :get_extension,
        :layout,
        :lookup_default,
        :meta,
        :parent_scene,
        :plottype,
        :reverse,
        :text_bb,
        :validate,
    )
    @test check_all_qualified_accesses_are_public(
        CausalStructures;
        ignore = ignore_names,
    ) === nothing
end
