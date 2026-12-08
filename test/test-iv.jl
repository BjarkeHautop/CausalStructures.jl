# Classic IV setup: Z --> X --> Y, U --> X, U --> Y
@testsnippet ClassicIVGraph begin
    function _classic_iv()
        DAG(directed(:Z, :X), directed(:X, :Y), directed(:U, :X), directed(:U, :Y))
    end
end

@testitem "is_valid_iv: Z is valid instrument in classic IV graph" setup = [ClassicIVGraph] tags =
    [:unit, :iv] begin
    cg = _classic_iv()
    @test is_valid_iv(cg, :X, :Y, [:Z])
end

@testitem "is_valid_iv: confounder U fails exclusion restriction" setup = [ClassicIVGraph] tags =
    [:unit, :iv] begin
    cg = _classic_iv()
    @test !is_valid_iv(cg, :X, :Y, [:U])
end

@testitem "is_valid_iv: empty set fails relevance condition" setup = [ClassicIVGraph] tags =
    [:unit, :iv] begin
    cg = _classic_iv()
    @test !is_valid_iv(cg, :X, :Y, Symbol[])
end

@testitem "is_valid_iv: X and Y are rejected from z" setup = [ClassicIVGraph] tags =
    [:unit, :iv] begin
    cg = _classic_iv()
    @test !is_valid_iv(cg, :X, :Y, [:X])
    @test !is_valid_iv(cg, :X, :Y, [:Y])
end

@testitem "is_valid_iv: a descendant of X is an instrument only without confounding" tags =
    [:unit, :iv] begin
    # Z <-- X <-- U --> Y stays open once X --> Y is cut, so Z is not an instrument.
    for cg in (DAG("X --> Z, X --> Y, U --> X + Y"), ADMG("X --> Z, X --> Y, X <-> Y"))
        @test !is_valid_iv(cg, :X, :Y, :Z)
        @test isempty(all_iv_sets(cg, :X, :Y; minimal = false))
    end
    cg = DAG("W --> X --> Z, X --> Y, U --> X + Y")
    @test all_iv_sets(cg, :X, :Y; minimal = false) == [[:W]]
    # Without confounding, cov(Z, Y) / cov(Z, X) is unbiased: Z is valid.
    @test is_valid_iv(DAG("X --> Z, X --> Y"), :X, :Y, :Z)
    # A descendant through the causal path is never valid.
    @test !is_valid_iv(DAG("X --> M --> Y, M --> Z"), :X, :Y, :Z)
end

@testitem "is_valid_iv: isolated node fails relevance" tags = [:unit, :iv] begin
    cg = DAG(
        directed(:Z, :X),
        directed(:X, :Y),
        directed(:U, :X),
        directed(:U, :Y),
        node(:W),
    )
    @test !is_valid_iv(cg, :X, :Y, [:W])
end

@testitem "is_valid_iv: direct effect Z --> Y violates exclusion restriction" tags =
    [:unit, :iv] begin
    cg = DAG(directed(:Z, :X), directed(:Z, :Y), directed(:X, :Y))
    @test !is_valid_iv(cg, :X, :Y, [:Z])
end

@testsnippet TwoInstrumentGraph begin
    function _two_iv()
        DAG(
            directed(:Z1, :X),
            directed(:Z2, :X),
            directed(:X, :Y),
            directed(:U, :X),
            directed(:U, :Y),
        )
    end
end

@testitem "is_valid_iv: set with multiple valid instruments" setup = [TwoInstrumentGraph] tags =
    [:unit, :iv] begin
    cg = _two_iv()
    @test is_valid_iv(cg, :X, :Y, [:Z1])
    @test is_valid_iv(cg, :X, :Y, [:Z2])
    @test is_valid_iv(cg, :X, :Y, [:Z1, :Z2])
end

@testitem "is_valid_iv: instrument with path through confounder is invalid" tags =
    [:unit, :iv] begin
    # Z --> U --> Y and U --> X: Z is d-connected to Y via Z --> U --> Y even given X
    cg = DAG(directed(:Z, :U), directed(:U, :X), directed(:U, :Y), directed(:X, :Y))
    @test !is_valid_iv(cg, :X, :Y, [:Z])
end

@testitem "all_iv_sets: returns the single valid instrument" setup = [ClassicIVGraph] tags =
    [:unit, :iv] begin
    cg = _classic_iv()
    sets = all_iv_sets(cg, :X, :Y)
    @test length(sets) == 1
    @test sets[1] == [:Z]
end

@testitem "all_iv_sets: returns multiple minimal IV sets" setup = [TwoInstrumentGraph] tags =
    [:unit, :iv] begin
    sets = all_iv_sets(_two_iv(), :X, :Y; minimal = true)
    @test length(sets) == 2
    @test any(s -> s == [:Z1], sets)
    @test any(s -> s == [:Z2], sets)
end

@testitem "all_iv_sets: non-minimal includes supersets" setup = [TwoInstrumentGraph] tags =
    [:unit, :iv] begin
    sets = all_iv_sets(_two_iv(), :X, :Y; minimal = false, max_size = 2)
    @test any(s -> s == [:Z1], sets)
    @test any(s -> s == [:Z2], sets)
    @test any(s -> sort(s) == [:Z1, :Z2], sets)
end

@testitem "all_iv_sets: no valid IV when all paths to X are confounded" tags = [:unit, :iv] begin
    # Only U --> X and U --> Y: no variable d-separated from Y given X in G_{do_x}
    cg = DAG(directed(:U, :X), directed(:U, :Y), directed(:X, :Y))
    sets = all_iv_sets(cg, :X, :Y)
    @test isempty(sets)
end

# ── ADMG ──────────────────────────────────────────────────────────────────────

@testitem "is_valid_iv (ADMG): Z is valid instrument with bidirected confounder" tags =
    [:unit, :iv] begin
    # X <-> Y encodes the hidden common cause; Z --> X is the instrument
    admg = ADMG(bidirected(:X, :Y), directed(:Z, :X), directed(:X, :Y))
    @test is_valid_iv(admg, :X, :Y, [:Z])
end

@testitem "is_valid_iv (ADMG): Z is valid instrument via bidirected edge into X" tags =
    [:unit, :iv] begin
    # Z <-> X is itself a bidirected (latent-confounded) edge, and X <-> Y is a
    # separate confounder: do(X) must remove both arrowheads into X so X stays a
    # collider on Z <-> X <-> Y, not a conditioned-open path.
    admg = ADMG(bidirected(:Z, :X), directed(:X, :Y), bidirected(:X, :Y))
    @test is_valid_iv(admg, :X, :Y, [:Z])
end

@testitem "is_valid_iv (ADMG): isolated node fails relevance" tags = [:unit, :iv] begin
    admg = ADMG(bidirected(:X, :Y), directed(:Z, :X), directed(:X, :Y))
    @test !is_valid_iv(admg, :X, :Y, [:X])
    @test !is_valid_iv(admg, :X, :Y, [:Y])
    @test !is_valid_iv(admg, :X, :Y, Symbol[])
end

@testitem "is_valid_iv (ADMG): bidirected Z <-> Y violates exclusion restriction" tags =
    [:unit, :iv] begin
    # Z <-> Y creates a hidden path from Z to Y not through X
    admg = ADMG(bidirected(:X, :Y), bidirected(:Z, :Y), directed(:Z, :X), directed(:X, :Y))
    @test !is_valid_iv(admg, :X, :Y, [:Z])
end

@testitem "all_iv_sets (ADMG): finds the valid instrument" tags = [:unit, :iv] begin
    admg = ADMG(bidirected(:X, :Y), directed(:Z, :X), directed(:X, :Y))
    sets = all_iv_sets(admg, :X, :Y)
    @test length(sets) == 1
    @test sets[1] == [:Z]
end

@testitem "all_iv_sets (ADMG): consistent with DAG latent projection" tags = [:unit, :iv] begin
    dag = DAG(directed(:U, :X), directed(:U, :Y), directed(:Z, :X), directed(:X, :Y))
    admg = latent_project(dag, [:U])
    @test all_iv_sets(dag, :X, :Y) == all_iv_sets(admg, :X, :Y)
end

# ── set-valued y ─────────────────────────────────────────────────────────────

@testitem "is_valid_iv/all_iv_sets: accepts Vector{Symbol} for y" tags = [:unit, :iv] begin
    dag = DAG(
        directed(:Z1, :X),
        directed(:Z2, :X),
        directed(:X, :Y1),
        directed(:X, :Y2),
        directed(:U, :X),
        directed(:U, :Y1),
        directed(:U, :Y2),
    )
    @test is_valid_iv(dag, :X, [:Y1, :Y2], [:Z1])
    @test !is_valid_iv(dag, :X, [:Y1, :Y2], [:U])
    @test Set(all_iv_sets(dag, :X, [:Y1, :Y2])) == Set([[:Z1], [:Z2]])
end

@testitem "is_valid_iv: accepts a bare Symbol for z" tags = [:unit, :iv] begin
    dag = DAG(directed(:Z, :X), directed(:X, :Y), directed(:U, :X), directed(:U, :Y))
    @test is_valid_iv(dag, :X, :Y, :Z) == is_valid_iv(dag, :X, :Y, [:Z])
    @test is_valid_iv(dag, :X, :Y, :U) == is_valid_iv(dag, :X, :Y, [:U])
end

# ── conditional instruments ──────────────────────────────────────────────────

@testitem "is_valid_iv: confounded instrument is valid given the confounder" tags =
    [:unit, :iv] begin
    for cg in (
        DAG("W --> Z + Y, Z --> X --> Y, U --> X + Y"),
        ADMG("W --> Z + Y, Z --> X --> Y, X <-> Y"),
    )
        @test !is_valid_iv(cg, :X, :Y, :Z)
        @test is_valid_iv(cg, :X, :Y, :Z, :W)
        @test is_valid_iv(cg, :X, :Y, [:Z], [:W])
        @test isempty(all_iv_sets(cg, :X, :Y))
        @test all_iv_sets(cg, :X, :Y, :W) == [[:Z]]
    end
end

@testitem "is_valid_iv: conditioning on a collider breaks an instrument" tags = [:unit, :iv] begin
    cg = DAG("Z --> X --> Y, U --> X + Y, Z --> C, V --> C + Y")
    @test is_valid_iv(cg, :X, :Y, :Z)
    @test !is_valid_iv(cg, :X, :Y, :Z, :C)
    @test !([:Z] in all_iv_sets(cg, :X, :Y, :C))
end

@testitem "is_valid_iv: inadmissible conditioning sets" tags = [:unit, :iv] begin
    cg = DAG("Z --> X --> Y --> D, U --> X + Y")
    @test is_valid_iv(cg, :X, :Y, :Z)
    @test !is_valid_iv(cg, :X, :Y, :Z, :D)
    @test isempty(all_iv_sets(cg, :X, :Y, :D))
    cg = DAG("Z --> X --> M --> Y, U --> X + Y")
    @test is_valid_iv(cg, :X, :Y, :Z)
    @test !is_valid_iv(cg, :X, :Y, :Z, :M)
    @test isempty(all_iv_sets(cg, :X, :Y, :M))
    @test !is_valid_iv(cg, :X, :Y, :Z, :X)
    @test !is_valid_iv(cg, :X, :Y, :Z, :Y)
    @test !is_valid_iv(cg, :X, :Y, :Z, :Z)
    cg = DAG("W --> Z + Y, Z --> X --> Y, X --> C")
    @test is_valid_iv(cg, :X, :Y, :Z, [:W, :C])
    # C opens the collider X on Z --> X <-- U --> Y.
    cg = DAG("W --> Z + Y, Z --> X --> Y, X --> C, U --> X + Y")
    @test is_valid_iv(cg, :X, :Y, :Z, :W)
    @test !is_valid_iv(cg, :X, :Y, :Z, [:W, :C])
end

@testitem "all_iv_sets: agrees with is_valid_iv under conditioning" tags = [:unit, :iv] begin
    graphs = (
        DAG("W --> Z1 + Y, Z1 --> X --> Y, Z2 --> X, Z2 --> C, V --> C + Y, U --> X + Y"),
        ADMG("W --> Z1 + Y, Z1 --> X --> Y, Z2 <-> X, Z2 --> C, C <-> Y, X <-> Y"),
    )
    for cg in graphs, w in (Symbol[], [:W], [:C], [:W, :C])
        universe = sort(setdiff(nodes(cg), [:X, :Y], w))
        candidates =
            [[[a] for a in universe]; [[a, b] for a in universe for b in universe if a < b]]
        expected = Set(c for c in candidates if is_valid_iv(cg, :X, :Y, c, w))
        @test Set(all_iv_sets(cg, :X, :Y, w; minimal = false, max_size = 2)) == expected
    end
end

# ── iv_set ───────────────────────────────────────────────────────────────────

@testitem "iv_set: prefers an unconditional instrument" tags = [:unit, :iv] begin
    @test iv_set(DAG("Z --> X --> Y, U --> X + Y"), :X, :Y) == (z = [:Z], w = Symbol[])
    @test iv_set(ADMG("Z --> X --> Y, X <-> Y"), :X, :Y) == (z = [:Z], w = Symbol[])
    cg = DAG("W --> Z1 + Y, Z1 --> X --> Y, Z2 --> X, U --> X + Y")
    @test iv_set(cg, :X, :Y) == (z = [:Z2], w = Symbol[])
end

@testitem "iv_set: finds the conditioning set" tags = [:unit, :iv] begin
    for cg in (
        DAG("W --> Z + Y, Z --> X --> Y, U --> X + Y"),
        ADMG("W --> Z + Y, Z --> X --> Y, X <-> Y"),
    )
        @test iv_set(cg, :X, :Y) == (z = [:Z], w = [:W])
    end
end

@testitem "iv_set: restrict" tags = [:unit, :iv] begin
    cg = DAG("W --> Z + Y, Z --> X --> Y, U --> X + Y")
    @test iv_set(cg, :X, :Y; restrict = [:Z, :X, :Y]) === nothing
    @test iv_set(cg, :X, :Y; restrict = [:W, :X, :Y]) === nothing
    @test iv_set(cg, :X, :Y; restrict = [:Z, :W]) == (z = [:Z], w = [:W])
end

@testitem "iv_set: no instrument" tags = [:unit, :iv] begin
    @test iv_set(DAG("X --> Y, U --> X + Y"), :X, :Y) === nothing
    @test iv_set(ADMG("Z --> X --> Y, X <-> Y, Z <-> Y"), :X, :Y) === nothing
    # The only separator of Z and Y is the mediator M.
    @test iv_set(DAG("Z --> X --> M --> Y, Z --> M, U --> X + Y"), :X, :Y) === nothing
end

@testitem "iv_set: include" tags = [:unit, :iv] begin
    cg = DAG("Z1 --> X, Z2 --> X, X --> Y, U --> X + Y, Z3")
    @test iv_set(cg, :X, :Y; include = :Z2) == (z = [:Z2], w = Symbol[])
    # Z3 is irrelevant on its own, so a relevant node joins it.
    @test iv_set(cg, :X, :Y; include = :Z3) == (z = [:Z1, :Z3], w = Symbol[])
    @test iv_set(cg, :X, :Y; include = [:Z1, :Z2]) == (z = [:Z1, :Z2], w = Symbol[])
    @test iv_set(cg, :X, :Y; include = :U) === nothing  # U --> Y breaks exclusion
    @test iv_set(cg, :X, :Y; include = :X) === nothing
    @test iv_set(cg, :X, :Y; include = :Z1, restrict = :Z2) === nothing
    cg2 = DAG("W --> Z + Y, Z --> X --> Y, U --> X + Y")
    @test iv_set(cg2, :X, :Y; include = :Z) == (z = [:Z], w = [:W])
end

@testitem "iv_set: include agrees with exhaustive search" tags = [:unit, :iv] begin
    using Random
    function exists_iv(cg, x, y, i)
        ns = nodes(cg)
        for e in ns
            e in (x, y) && continue
            z = e == i ? [i] : [i, e]
            rest = setdiff(ns, [x, y, i, e])
            for mask = 0:(2^length(rest)-1)
                w = [rest[k] for k in eachindex(rest) if isodd(mask >> (k - 1))]
                is_valid_iv(cg, x, y, z, w) && return true
            end
        end
        return false
    end
    rng = Xoshiro(2)
    for trial = 1:200
        cg = if isodd(trial)
            generate_graph(rng, 6; p = 0.35)
        else
            generate_graph(rng, 6; p = 0.35, class = ADMG, latents = 2)
        end
        ns = nodes(cg)
        length(ns) < 3 && continue
        x, y, i = ns[randperm(rng, length(ns))[1:3]]
        r = iv_set(cg, x, y; include = i)
        @test (r !== nothing) == exists_iv(cg, x, y, i)
        r === nothing || @test i in r.z && is_valid_iv(cg, x, y, r.z, r.w)
    end
end

@testitem "iv_set: agrees with exhaustive search" tags = [:unit, :iv] begin
    using Random
    function exists_iv(cg, x, y)
        ns = nodes(cg)
        for z in ns
            z in (x, y) && continue
            rest = setdiff(ns, [x, y, z])
            for mask = 0:(2^length(rest)-1)
                w = [rest[i] for i in eachindex(rest) if isodd(mask >> (i - 1))]
                is_valid_iv(cg, x, y, z, w) && return true
            end
        end
        return false
    end
    rng = Xoshiro(1)
    for trial = 1:200
        cg = if isodd(trial)
            generate_graph(rng, 6; p = 0.35)
        else
            generate_graph(rng, 6; p = 0.35, class = ADMG, latents = 2)
        end
        ns = nodes(cg)
        length(ns) < 3 && continue
        x, y = ns[randperm(rng, length(ns))[1:2]]
        r = iv_set(cg, x, y)
        @test (r !== nothing) == exists_iv(cg, x, y)
        r === nothing || @test is_valid_iv(cg, x, y, r.z, r.w)
    end
end

@testitem "all_iv_sets: minimal = true respects max_size" tags = [:unit, :iv] begin
    dag = DAG("Z --> X --> Y")
    @test isempty(all_iv_sets(dag, :X, :Y; max_size = 0))
    @test all_iv_sets(dag, :X, :Y; max_size = 1) == [[:Z]]
    # `include` counts towards max_size, whether or not it is relevant itself.
    @test isempty(all_iv_sets(dag, :X, :Y; include = :Z, max_size = 0))
    @test all_iv_sets(dag, :X, :Y; include = :Z, max_size = 1) == [[:Z]]

    # Z is excluded given Q but not relevant, so a minimal set needs one more node.
    dag2 = DAG("Q --> X, Q --> Z, X --> Y, Z2 --> X")
    @test isempty(all_iv_sets(dag2, :X, :Y, :Q; include = :Z, max_size = 1))
    @test all_iv_sets(dag2, :X, :Y, :Q; include = :Z, max_size = 2) == [[:Z, :Z2]]
end
