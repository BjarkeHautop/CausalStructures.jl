using CausalStructures
using CairoMakie
using Documenter
using DocumenterCitations
using DocumenterCodeBlocks
using DocumenterDocstringStyle

bib = CitationBibliography(joinpath(@__DIR__, "src", "references.bib"); style = :authoryear)

# Copy the root CHANGELOG.md into the docs, linking each release header to its
# GitHub release tag (e.g. `## [0.6.0] - 2026-09-14` -> a link to the v0.6.0 release)
# and each pull request reference (e.g. `(#26)`) to its pull request.
const _repo_url = "https://github.com/BjarkeHautop/CausalStructures.jl"

function _add_release_links(line::AbstractString)
    m = match(r"^## \[([0-9]+\.[0-9]+\.[0-9]+)\] (.*)$", line)
    m === nothing && return line
    tag, rest = m.captures
    return "## [$tag]($_repo_url/releases/tag/v$tag) $rest"
end

# `m` is the whole match, e.g. "(#26)"
_add_pr_links(line::AbstractString) =
    replace(line, r"\(#[0-9]+\)" => m -> "([$(m[2:end-1])]($_repo_url/pull/$(m[3:end-1])))")

let changelog_path = joinpath(@__DIR__, "src", "85-changelog.md")
    open(changelog_path, "w") do io
        println(
            io,
            """
            ```@meta
            EditURL = "$_repo_url/blob/main/CHANGELOG.md"
            ```
            """,
        )
        for line in eachline(joinpath(dirname(@__DIR__), "CHANGELOG.md"))
            println(io, _add_pr_links(_add_release_links(line)))
        end
    end
end

const _makie_ext = Base.get_extension(CausalStructures, :MakieExt)

DocMeta.setdocmeta!(
    CausalStructures,
    :DocTestSetup,
    :(using CausalStructures);
    recursive = true,
)

DocMeta.setdocmeta!(
    _makie_ext,
    :DocTestSetup,
    :(using CausalStructures, CairoMakie);
    recursive = true,
)

# Add titles of sections and overrides page titles
const titles = Dict(
    "03-why-causal-graphs.md" => "Why Causal Graphs?",
    "05-quick-guide.md" => "Getting Started",
    "15-equivalence-classes.md" => "Equivalence Classes",
    "20-causal-identification.md" => "Causal Identification",
    "25-pag-causal-effects.md" => "PAG Causal Effects",
    "30-clinical-trial.md" => "Case Study: A Clinical Trial",
    "40-plotting.md" => "Plotting",
    "70-benchmarks.md" => "Benchmarks",
    "75-design.md" => "Design",
    "80-preferences.md" => "Preferences",
    "85-changelog.md" => "Changelog",
    "90-bibliography.md" => "Bibliography",
    "91-developer.md" => "Contributing",
    "95-reference" => "Reference",
)

function recursively_list_pages(folder; path_prefix = "")
    pages_list = Any[]

    # A subfolder's own index.md (if any) becomes its overview page, listed
    # first within that subfolder. The root index.md is handled separately by
    # `list_pages`, so skip this for the top-level call (empty path_prefix).
    if path_prefix != "" && isfile(joinpath(folder, "index.md"))
        folder_title = get(titles, path_prefix, path_prefix)
        push!(pages_list, "$folder_title overview" => joinpath(path_prefix, "index.md"))
    end

    for file in readdir(folder)
        if file == "index.md"
            # We add index.md separately to make sure it is the first in the list
            continue
        end
        # this is the relative path according to our prefix, not @__DIR__, i.e., relative to `src`
        relpath = joinpath(path_prefix, file)
        # full path of the file
        fullpath = joinpath(folder, relpath)

        if isdir(fullpath)
            # If this is a folder, enter the recursion case
            subsection = recursively_list_pages(fullpath; path_prefix = relpath)

            # Ignore empty folders
            if length(subsection) > 0
                title = if haskey(titles, relpath)
                    titles[relpath]
                else
                    @error "Bad usage: '$relpath' does not have a title set. Fix in 'docs/make.jl'"
                    relpath
                end
                push!(pages_list, title => subsection)
            end

            continue
        end

        if splitext(file)[2] != ".md" # non .md files are ignored
            continue
        elseif haskey(titles, relpath) # case 'title => path'
            push!(pages_list, titles[relpath] => relpath)
        else # case 'title'
            push!(pages_list, relpath)
        end
    end

    return pages_list
end

# Sidebar sections for top-level pages. Files stay in `src/` (so URLs don't change);
# each section appears where its first page would have been. Pages not listed here
# stay at the top level.
const sections = Dict(
    "03-why-causal-graphs.md" => "Tutorials",
    "05-quick-guide.md" => "Tutorials",
    "30-clinical-trial.md" => "Tutorials",
    "15-equivalence-classes.md" => "Guides",
    "20-causal-identification.md" => "Guides",
    "25-pag-causal-effects.md" => "Guides",
    "40-plotting.md" => "Guides",
    "80-preferences.md" => "Guides",
    "70-benchmarks.md" => "Explanations",
    "75-design.md" => "Explanations",
)

_page_path(entry::Pair) = entry.second isa AbstractString ? entry.second : nothing
_page_path(entry::AbstractString) = entry

function group_into_sections(pages_list)
    grouped = Any[]
    section_pages = Dict{String,Vector{Any}}()
    for entry in pages_list
        section = get(sections, something(_page_path(entry), ""), nothing)
        if section === nothing
            push!(grouped, entry)
        elseif haskey(section_pages, section)
            push!(section_pages[section], entry)
        else
            section_pages[section] = Any[entry]
            push!(grouped, section => section_pages[section])
        end
    end
    return grouped
end

function list_pages()
    root_dir = joinpath(@__DIR__, "src")
    pages_list = group_into_sections(recursively_list_pages(root_dir))

    return ["index.md"; pages_list]
end

makedocs(;
    modules = [CausalStructures, _makie_ext],
    checkdocs_ignored_modules = [_makie_ext],
    authors = "Bjarke Hautop Kristensen <bjarke.hautop@gmail.com>",
    repo = "https://github.com/BjarkeHautop/CausalStructures.jl/blob/{commit}{path}#{line}",
    sitename = "CausalStructures.jl",
    format = Documenter.HTML(;
        canonical = "https://BjarkeHautop.github.io/CausalStructures.jl",
        repolink = "https://github.com/BjarkeHautop/CausalStructures.jl",
        example_size_threshold = nothing,
        size_threshold_ignore = [
            "index.md",
            "03-why-causal-graphs.md",
            "05-quick-guide.md",
            "15-equivalence-classes.md",
            "20-causal-identification.md",
            "25-pag-causal-effects.md",
            "30-clinical-trial.md",
            "40-plotting.md",
            "70-benchmarks.md",
            "95-reference/20-queries.md",
            "95-reference/40-adjustment.md",
        ],
    ),
    pages = list_pages(),
    plugins = [
        bib,
        CodeBlocks(line_numbers = false),
        SchemaConfig(
            order = [
                "Arguments",
                "Keywords",
                "Returns",
                "Attributes",
                "Throws",
                "Notes",
                "Examples",
                "See also",
                "References",
                "Extended help",
            ],
            theme = :rustdoc,
            strict = true,
            skip_unexported = true,
            no_check = Any[
                _makie_ext.causalgraphplot,
                _makie_ext.causalgraphplot!,
                plot,
                plot!,
            ],
        ),
    ],
)

deploydocs(; repo = "github.com/BjarkeHautop/CausalStructures.jl")
