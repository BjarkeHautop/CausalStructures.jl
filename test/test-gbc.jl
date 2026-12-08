# Tests for backdoor_set (Generalized Backdoor Criterion, Maathuis & Colombo 2015).


# ── DAG (Corollary 4.1) ───────────────────────────────────────────────────────

@testitem "backdoor_set DAG: classic confounder" tags = [:unit, :gbc] begin
    cg = DAG("A --> X --> Y, A --> Y")
    @test sort(backdoor_set(cg, :X, :Y)) == [:A]
    @test backdoor_set(cg, :Y, :A) === nothing  # A is a parent of Y
end

@testitem "backdoor_set DAG: no parents gives empty set" tags = [:unit, :gbc] begin
    cg = DAG(directed(:X, :Y))
    @test backdoor_set(cg, :X, :Y) == Symbol[]
end

@testitem "backdoor_set DAG: agrees with a valid adjustment set when it exists" tags =
    [:unit, :gbc] begin
    cg = DAG("C --> X, X --> F, X --> D --> Y, A --> X, A --> K --> Y, D --> G, Y --> H")
    z = backdoor_set(cg, :X, :Y)
    @test z !== nothing
    @test is_valid_adjustment(cg, :X, :Y, z)
end

@testitem "backdoor_set DAG/ADMG: node sets agree with exhaustive search" tags =
    [:unit, :gbc] begin
    using Random
    function exists_backdoor(cg, xs, ys)
        rest = setdiff(nodes(cg), xs, ys)
        for mask = 0:(2^length(rest)-1)
            z = [rest[k] for k in eachindex(rest) if isodd(mask >> (k - 1))]
            is_valid_backdoor(cg, xs, ys, z) && return true
        end
        return false
    end
    rng = Xoshiro(4)
    for trial = 1:300
        cg = if isodd(trial)
            generate_graph(rng, 6; p = 0.35)
        else
            generate_graph(rng, 6; p = 0.35, class = ADMG, latents = 2)
        end
        ns = nodes(cg)
        length(ns) < 4 && continue
        perm = ns[randperm(rng, length(ns))]
        nx = rand(rng, 1:2)
        xs, ys = perm[1:nx], perm[(nx+1):(nx+rand(rng, 1:2))]
        z = backdoor_set(cg, xs, ys)
        @test (z !== nothing) == exists_backdoor(cg, xs, ys)
        z === nothing && continue
        @test is_valid_backdoor(cg, xs, ys, z)
        if length(xs) > 1
            @test !any(v -> is_valid_backdoor(cg, xs, ys, setdiff(z, [v])), z)
        end
    end
end

@testitem "backdoor_set DAG: node sets" tags = [:unit, :gbc] begin
    cg = DAG("L1 --> X1 + Y, L2 --> X2 + Y, X1 --> Y, X2 --> Y")
    @test sort(backdoor_set(cg, [:X1, :X2], :Y)) == [:L1, :L2]
    @test backdoor_set(cg, [:X1], :Y) == backdoor_set(cg, :X1, :Y)
    @test backdoor_set(cg, :X1, [:Y, :X2]) == [:L1]
    @test backdoor_set(cg, :Y, [:L1, :X1]) === nothing  # L1 is a parent of Y
    @test backdoor_set(cg, [:X1, :X2], :Y; restrict = [:L1]) === nothing
end

# ── CPDAG (Corollary 4.2) ─────────────────────────────────────────────────────

@testitem "backdoor_set CPDAG: unshielded colliders protect the parents" tags =
    [:unit, :gbc] begin
    # A --> X <-- C protects both edges into X; X --> Y is the edge of interest.
    cpdag = CPDAG("A --> X <-- C, X --> Y")
    @test sort(backdoor_set(cpdag, :X, :Y)) == [:A, :C]
end

@testitem "backdoor_set CPDAG: undirected edge to Y makes Y a possible descendant" tags =
    [:unit, :gbc] begin
    # A, C confound both X and Y (each is adjacent to both), so X --- Y stays
    # undirected under Meek closure: neither v-structure gives R1 a witness
    # parent that is *not* adjacent to the other endpoint.
    cpdag = CPDAG("A --> X <-- C, A --> Y <-- C, X --- Y")
    @test backdoor_set(cpdag, :X, :Y) === nothing
end

@testitem "backdoor_set CPDAG: possibly directed path shielded only by a removed edge" tags =
    [:unit, :gbc] begin
    # X --- A --> Y is shielded by X --> Y in the CPDAG, but that edge is gone
    # in C_X, so Y is still a possible descendant of X there. In the DAG with
    # A --> X, the backdoor path X <-- A --> Y is open given the (empty)
    # parent set, and A cannot be used since X --> A in another DAG.
    cpdag = CPDAG("X --- A, A --> Y, X --> Y, B --> Y")
    @test backdoor_set(cpdag, :X, :Y) === nothing
    @test !all(d -> is_valid_backdoor(d, :X, :Y, Symbol[]), enumerate_dags(cpdag))
end

@testitem "backdoor_set CPDAG: Y a parent of X has no generalized back-door set" tags =
    [:unit, :gbc] begin
    cpdag = CPDAG("A --> X <-- C, X --> Y")
    @test backdoor_set(cpdag, :Y, :X) === nothing  # X is a parent of Y
end

@testitem "backdoor_set: no method for MPDAG or plain PDAG (unproven scope)" tags =
    [:unit, :gbc] begin
    # Corollary 4.2 doesn't generalize to MPDAG/PDAG -- see the docstring.
    mpdag = MPDAG("Y --> X")
    @test_throws MethodError backdoor_set(mpdag, :X, :Y)

    pdag = PDAG("Y --> X")
    @test_throws MethodError backdoor_set(pdag, :X, :Y)
end

@testitem "backdoor_set CPDAG: agrees with is_valid_adjustment when it exists" tags =
    [:unit, :gbc] begin
    cpdag = CPDAG("A --> X <-- C, X --> Y")
    z = backdoor_set(cpdag, :X, :Y)
    @test z !== nothing
    @test is_valid_adjustment(cpdag, :X, :Y, z)
end

# ── MAG (Corollary 4.3) ───────────────────────────────────────────────────────

@testitem "backdoor_set MAG: confounder blocks the backdoor path" tags = [:unit, :gbc] begin
    mag = MAG(bidirected(:A, :X), directed(:A, :M), directed(:M, :Y), directed(:X, :Y))
    z = backdoor_set(mag, :X, :Y)
    @test z == [:A]
    @test is_valid_adjustment(mag, :X, :Y, z)
end

@testitem "backdoor_set MAG: invisible edge is not identifiable" tags = [:unit, :gbc] begin
    # X --> Y with no other nodes: no witness exists, so the edge is invisible
    # and Y remains adjacent to X in M_X.
    mag = MAG(directed(:X, :Y))
    @test backdoor_set(mag, :X, :Y) === nothing
end

@testitem "backdoor_set MAG: bidirected edge unrelated to Y needs no adjustment" tags =
    [:unit, :gbc] begin
    # A <-> X confounds A and X only; it does not open a path to Y.
    mag = MAG(bidirected(:A, :X), directed(:X, :Y))
    @test backdoor_set(mag, :X, :Y) == Symbol[]
end

@testitem "backdoor_set MAG: rejects graphs with undirected (selection-variable) edges" tags =
    [:unit, :gbc] begin
    mag = MAG(undirected(:A, :X), directed(:X, :Y))
    @test_throws ArgumentError backdoor_set(mag, :X, :Y)
end

# ── PAG (Theorem 4.1) ─────────────────────────────────────────────────────────

@testitem "backdoor_set PAG: agrees with the underlying MAG when the class is fully resolved" tags =
    [:unit, :gbc] begin
    # A and B are both witnesses for a definite arrowhead into X: A o-> X and
    # B o-> X, so every MAG in the class has A, B as into-X edges (k matches).
    mag = MAG(directed(:B, :X), bidirected(:A, :X), directed(:A, :Y), directed(:X, :Y))
    pag = mag_to_pag(mag)
    z_mag = backdoor_set(mag, :X, :Y)
    z_pag = backdoor_set(pag, :X, :Y)
    @test z_mag == [:A, :B]
    @test sort(z_pag) == [:A, :B]
    @test is_valid_adjustment(pag, :X, :Y, z_pag)
end

@testitem "backdoor_set PAG: circle uncertainty at X can make no set identifiable" tags =
    [:unit, :gbc] begin
    # A o-o M and A o-o X: some MAGs in the class direct X --> A, opening a
    # path through A that no single adjustment set blocks for every member.
    mag = MAG(bidirected(:A, :X), directed(:A, :M), directed(:M, :Y), directed(:X, :Y))
    pag = mag_to_pag(mag)
    @test backdoor_set(pag, :X, :Y) === nothing
end

@testitem "backdoor_set PAG: rejects graphs with undirected (selection-variable) edges" tags =
    [:unit, :gbc] begin
    # A 4-cycle of undirected edges is a closed selection-bias PAG (forced by
    # Meek-style rule R5) that round-trips through mag_to_pag as literal ---.
    mag =
        MAG(undirected(:A, :B), undirected(:B, :C), undirected(:C, :D), undirected(:A, :D))
    pag = mag_to_pag(mag)
    @test_throws ArgumentError backdoor_set(pag, :A, :B)
end

# ── ADMG  ─────────────────────────────────────────────────────────────────────

@testitem "backdoor_set ADMG: classic confounder" tags = [:unit, :gbc] begin
    admg = ADMG("A --> X --> Y, A --> Y")
    @test sort(backdoor_set(admg, :X, :Y)) == [:A]
    @test backdoor_set(admg, :Y, :A) === nothing  # A is a parent of Y
end

@testitem "backdoor_set ADMG: no other nodes gives empty set" tags = [:unit, :gbc] begin
    admg = ADMG(directed(:X, :Y))
    @test backdoor_set(admg, :X, :Y) == Symbol[]
end

@testitem "backdoor_set ADMG: latent confounder on the path is a valid witness" tags =
    [:unit, :gbc] begin
    admg = ADMG("A --> X --> Y, A <-> Y")
    z = backdoor_set(admg, :X, :Y)
    @test z == [:A]
    @test is_valid_adjustment(admg, :X, :Y, z)
end

@testitem "backdoor_set ADMG: direct latent confounder between X and Y is unidentifiable" tags =
    [:unit, :gbc] begin
    # X --> Y (direct effect) plus X <-> Y (latent confounder): removing the
    # directed edge in M_X still leaves X <-> Y, so Y stays adjacent to X.
    admg = ADMG(directed(:X, :Y), bidirected(:X, :Y))
    @test backdoor_set(admg, :X, :Y) === nothing
end

@testitem "backdoor_set ADMG: agrees with all_backdoor_sets" tags = [:unit, :gbc] begin
    admg = ADMG("L1 --> X1, L1 --> Y, L2 --> X2, L2 --> Y, X1 --> Y, X2 --> Y")
    z = backdoor_set(admg, :X1, :Y)
    @test z !== nothing
    @test is_valid_backdoor(admg, :X1, :Y, z)
    @test any(s -> s == z, all_backdoor_sets(admg, :X1, :Y))
end

@testitem "backdoor_set ADMG: consistent with DAG latent projection" tags = [:unit, :gbc] begin
    dag = DAG(
        directed(:W, :A),
        directed(:W, :B),
        directed(:A, :X),
        directed(:A, :Y),
        directed(:X, :Y),
    )
    admg = latent_project(dag, [:W])
    z_dag = backdoor_set(dag, :X, :Y)
    z_admg = backdoor_set(admg, :X, :Y)
    @test z_dag !== nothing && z_admg !== nothing
    @test is_valid_backdoor(admg, :X, :Y, z_admg)
    @test is_valid_backdoor(dag, :X, :Y, z_admg)
end
