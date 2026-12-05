@testitem "id: no confounding gives the conditional" tags = [:unit, :id] begin
    cg = DAG("X --> Y")
    @test id(cg, :X, :Y) == prob(:Y; given = [:X])
end

@testitem "id: back-door graph gives the g-formula" tags = [:unit, :id] begin
    cg = DAG("Z --> X + Y, X --> Y")
    @test string(id(cg, :X, :Y)) == "Σ_{Z} P(Y | X, Z) P(Z)"
end

@testitem "id: front-door graph" tags = [:unit, :id] begin
    cg = ADMG("X --> M, M --> Y, X <-> Y")

    # The inner sum ranges over a value of X distinct from the intervened one,
    # so it must be printed under a fresh name.
    @test string(id(cg, :X, :Y)) == "Σ_{M} P(M | X) (Σ_{X'} P(X') P(Y | M, X'))"
end

@testitem "id: bow arc is not identifiable" tags = [:unit, :id] begin
    cg = ADMG("X --> Y, X <-> Y")
    @test id(cg, :X, :Y) === nothing
end

@testitem "id: instrument does not identify nonparametrically" tags = [:unit, :id] begin
    cg = ADMG("Z --> X, X --> Y, X <-> Y")
    @test id(cg, :X, :Y) === nothing
end

@testitem "id: latent projection of a confounded DAG reproduces the bow arc" tags =
    [:unit, :id] begin
    dag = DAG("U --> X + Y, X --> Y")
    admg = latent_project(dag, [:U])

    @test id(admg, :X, :Y) === nothing
end

@testitem "id: a DAG argument is treated as an ADMG" tags = [:unit, :id] begin
    dag = DAG("Z --> X + Y, X --> Y")
    admg = reclass(dag, ADMG)

    @test id(dag, :X, :Y) == id(admg, :X, :Y)
end

@testitem "id: joint outcomes and multiple interventions" tags = [:unit, :id] begin
    cg = DAG("Z --> X + Y, X --> Y")
    @test string(id(cg, [:X], [:Y, :Z])) == "P(Y | X, Z) P(Z)"

    fork = DAG("X --> Y, Z --> Y")
    @test id(fork, [:X, :Z], :Y) == prob(:Y; given = [:X, :Z])
end

@testitem "id: effect on a non-descendant is the marginal" tags = [:unit, :id] begin
    cg = DAG("X --> Y")
    # Y has no effect on X, so P(X | do(Y)) = P(X).
    @test id(cg, :Y, :X) == prob(:X)
end

@testitem "id: identifiable effect in a graph with two districts" tags = [:unit, :id] begin
    cg = ADMG("A --> B, B --> C, C --> D, A <-> C, B <-> D")
    result = id(cg, :B, :D)

    @test result !== nothing
    # Line 3 adds A to the intervention set, so A survives as a free variable.
    @test string(result) ==
          "Σ_{C} (Σ_{A'} P(A') P(C | A', B)) (Σ_{B'} P(B' | A) P(D | A, B', C))"
end

@testitem "id: reproduces the worked example of Shpitser & Pearl (2008)" tags = [:unit, :id] begin
    # Figure 3(a) of the paper, whose structure is pinned down by the four
    # intermediate results quoted in the walkthrough on p. 1953.
    cg = ADMG("W1 --> X, X --> Y1, W2 --> Y2, W1 <-> Y1, W1 <-> W2, W2 <-> Y2")

    # The paper's intermediate steps: C(G \ X) is a single district, and
    # removing W1 as well splits it into {Y1} and {W2, Y2}.
    @test length(districts(subgraph(cg, [:W1, :Y1, :W2, :Y2]))) == 1
    @test Set(Set.(districts(subgraph(cg, [:Y1, :W2, :Y2])))) ==
          Set([Set([:Y1]), Set([:W2, :Y2])])

    # The paper's answer: Σ_{w2} P(w2, y2) Σ_{w1} P(y1 | x, w1) P(w1), with the
    # leading sum contracted to P(y2) since nothing else under it mentions W2.
    @test string(id(cg, :X, [:Y1, :Y2])) == "P(Y2) (Σ_{W1} P(W1) P(Y1 | W1, X))"
end

@testitem "id: Q[S] conditionals become ratios of marginals" tags = [:unit, :id] begin
    # Line 7 hands a factorized Q[S'] down to a recursive call that reaches
    # line 6 again, so the conditionals there cannot be read off the original
    # joint and are emitted as ratios instead. This is the only branch of
    # `_conditional` that produces a quotient node.
    cg = ADMG(
        "A --> B, A --> D, B --> C, B --> D, C --> E, " *
        "A <-> C, A <-> E, B <-> D, D <-> E",
    )
    result = id(cg, :C, :E)

    @test result.kind === :quotient
    # The denominator sums over E as well, and no other factor there mentions
    # it, so P(E | A, B, C) sums away and only the numerator keeps it.
    @test string(result) ==
          "(Σ_{A} P(A) P(C | A, B) P(E | A, B, C)) / (Σ_{A} P(A) P(C | A, B))"
end

@testitem "id: rejects malformed queries" tags = [:unit, :id] begin
    cg = DAG("Z --> X + Y, X --> Y")

    @test_throws ArgumentError id(cg, :X, :X)
    @test_throws ArgumentError id(cg, :Q, :Y)
    @test_throws ArgumentError id(cg, :X, :Q)
    @test_throws ArgumentError id(cg, Symbol[], :Y)
    @test_throws ArgumentError id(cg, :X, Symbol[])
end

@testitem "id: pruning recovers the front-door formula" tags = [:unit, :id] begin
    cg = ADMG("W --> X, X --> M, M --> Y, X <-> Y")
    @test string(id(cg, :X, :Y)) == "Σ_{M} P(M | W, X) (Σ_{X'} P(X' | W) P(Y | M, W, X'))"
    @test string(id(cg, :X, :Y; prune = true)) ==
          "Σ_{M} P(M | X) (Σ_{X'} P(X') P(Y | M, X'))"
end

@testitem "id: pruning drops nodes joined to Y only through X" tags = [:unit, :id] begin
    # Figure 2 of Tikka & Karvanen (2018), Corollary 11.
    cg = ADMG("W1 --> W2 + X, W2 --> X, W1 <-> W2 + X, X --> Z, Z --> Y, X <-> Y")
    @test string(id(cg, :X, :Y; prune = true)) ==
          "Σ_{Z} (Σ_{X'} P(X') P(Y | X', Z)) P(Z | X)"
end

@testitem "id: pruning drops nodes joined to the rest through one node" tags = [:unit, :id] begin
    # Figures 5 and 6 of Tikka & Karvanen (2018), Corollary 13.
    cg = ADMG("W1 --> W2 + Z, W2 --> Z, W1 <-> W2 + Z, X --> Z, Z --> Y, X <-> Y")
    @test string(id(cg, :X, :Y; prune = true)) ==
          "Σ_{Z} (Σ_{X'} P(X') P(Y | X', Z)) P(Z | X)"

    cg = ADMG(
        "W1 --> W2 + Z2, W1 <-> W2, W2 <-> Z2, Z2 --> Z1, Z1 --> X, X --> Y, Z2 <-> X + Y",
    )
    @test string(id(cg, :X, :Y; prune = true)) ==
          "(Σ_{Z2} P(Z2) P(X | Z1, Z2) P(Y | X, Z1, Z2)) / (Σ_{Z2} P(Z2) P(X | Z1, Z2))"
end

@testitem "id: pruning makes a node latent for a single treatment" tags = [:unit, :id] begin
    # Figure 7 of Tikka & Karvanen (2018), Corollary 16: Z3 is made latent.
    cg = ADMG("Z2 --> X + Z1 + Z3 + Y, X --> Z1, Z1 --> Y, Z3 --> Y, X <-> Z2 + Z3 + Y")
    @test string(id(cg, :X, :Y; prune = true)) ==
          "Σ_{Z1, Z2} (Σ_{X'} P(X' | Z2) P(Y | X', Z1, Z2)) P(Z1 | X, Z2) P(Z2)"
end

@testitem "id: pruning applies within the recursion" tags = [:unit, :id] begin
    # Figure 10 of Tikka & Karvanen (2018): Z3 is dropped from the subproblem
    # over {Z2, Z3, X, Y}, which removes the outer sum over Z3.
    cg = ADMG("Z2 --> Z1, Z1 --> X, Z3 --> Z1 + Y, X --> Y, Z2 <-> X + Y, Z3 <-> Y")
    @test string(id(cg, :X, :Y; prune = true)) ==
          "(Σ_{Z2, Z3} P(Z2) P(Z3 | Z2) P(X | Z1, Z2, Z3) P(Y | X, Z1, Z2, Z3)) / " *
          "(Σ_{Z2, Z3} P(Z2) P(Z3 | Z2) P(X | Z1, Z2, Z3))"
end

@testitem "id: pruning never drops an outcome" tags = [:unit, :id] begin
    cg = DAG("X --> Y1, Z --> Y2")
    @test string(id(cg, :X, [:Y1, :Y2]; prune = true)) == "P(Y1 | X) P(Y2)"
end

@testitem "id: pruning keeps unidentifiable effects unidentifiable" tags = [:unit, :id] begin
    @test id(ADMG("X --> Y, X <-> Y, W --> X"), :X, :Y; prune = true) === nothing
    @test id(ADMG("X --> Y, X <-> Y"), :X, :Y; prune = true) === nothing
end

@testitem "idc: rule 2 moves the conditioning variable into the intervention" tags =
    [:unit, :id] begin
    cg = DAG("Z --> X + Y, X --> Y")

    # Z is a non-descendant of X, so conditioning on it is the same as
    # intervening on it and the g-formula collapses to a single conditional.
    @test idc(cg, :X, :Y; given = :Z) == prob(:Y; given = [:X, :Z])
end

@testitem "idc: with an empty conditioning set it reduces to id" tags = [:unit, :id] begin
    cg = DAG("Z --> X + Y, X --> Y")
    @test idc(cg, :X, :Y) == id(cg, :X, :Y)
end

@testitem "idc: front-door graph conditioned on the mediator" tags = [:unit, :id] begin
    cg = ADMG("X --> M, M --> Y, X <-> Y")
    @test string(idc(cg, :X, :Y; given = :M)) == "Σ_{X'} P(X') P(Y | M, X')"
end

@testitem "idc: inherits unidentifiability from id" tags = [:unit, :id] begin
    cg = ADMG("X --> Y, X <-> Y, W --> Y")
    @test idc(cg, :X, :Y; given = :W) === nothing
end

@testitem "idc: rejects overlapping argument sets" tags = [:unit, :id] begin
    cg = DAG("Z --> X + Y, X --> Y")

    @test_throws ArgumentError idc(cg, :X, :Y; given = :X)
    @test_throws ArgumentError idc(cg, :X, :Y; given = :Y)
    @test_throws ArgumentError idc(cg, :X, :Y; given = :Q)
end

@testitem "idc: pruning is applied to the underlying id calls" tags = [:unit, :id] begin
    cg = ADMG("W --> X, X --> M, M --> Y, X <-> Y, Y --> C")
    @test string(idc(cg, :X, :Y; given = :C, prune = true)) ==
          "(P(C | Y) (Σ_{M} P(M | X) (Σ_{X'} P(X') P(Y | M, X')))) / " *
          "(Σ_{Y'} P(C | Y') (Σ_{M} P(M | X) (Σ_{X'} P(X') P(Y' | M, X'))))"
end
