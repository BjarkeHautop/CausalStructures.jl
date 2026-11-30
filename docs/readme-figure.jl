# Renders the Quick Start figure shown in README.md, in a light and a dark variant.
# Run from the repository root with: julia --project=docs docs/readme-figure.jl

using CausalStructures
using CairoMakie

dag = DAG("U --> X + M, M --> N, N --> Y, X --> Y")
admg = latent_project(dag, :U)

pos = Dict(:U => (0, 1), :X => (0, 0), :M => (1, 1), :N => (2, 1), :Y => (2, 0))

function readme_figure(fg)
    fig = Figure(; size = (720, 260), backgroundcolor = :transparent)
    style = (;
        layout = pos,
        node_color = :transparent,
        node_strokecolor = fg,
        node_label_color = fg,
        edge_color = fg,
    )
    for (i, (cg, title)) in enumerate(((dag, "DAG"), (admg, "ADMG after projecting out U")))
        ax = Axis(
            fig[1, i];
            aspect = DataAspect(),
            title = title,
            titlecolor = fg,
            backgroundcolor = :transparent,
        )
        hidedecorations!(ax)
        hidespines!(ax)
        plot!(ax, cg; style...)
    end
    return fig
end

assets = joinpath(@__DIR__, "src", "assets")
save(joinpath(assets, "readme-example.svg"), readme_figure(:black))
save(joinpath(assets, "readme-example-dark.svg"), readme_figure(:white))
