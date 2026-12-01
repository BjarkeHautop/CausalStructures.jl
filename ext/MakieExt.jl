module MakieExt

using CausalStructures
import Makie
using Makie: Point2f

const _Tail = CausalStructures.Tail
const _Arrow = CausalStructures.Arrow
const _Circle = CausalStructures.Circle

include("MakieExt/styles.jl")
include("MakieExt/layout.jl")
include("MakieExt/nodes.jl")
include("MakieExt/routing.jl")
include("MakieExt/draw.jl")
include("MakieExt/recipe.jl")

end
