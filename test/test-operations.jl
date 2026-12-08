# Tests adapted in part from caugi/tests/testthat/test-operations.R


# ── skeleton ──────────────────────────────────────────────────────────────────

@testitem "skeleton on DAG produces UG with same skeleton" tags = [:unit, :operations] begin
    cg = DAG(
        directed(:A, :B),
        directed(:B, :C),
        directed(:C, :D),
        directed(:D, :E),
        node(:F),
        node(:G),
    )
    skel = skeleton(cg)
    @test skel isa UG
    @test Set(nodes(skel)) == Set(nodes(cg))
    @test all(
        e -> e.src_end == CausalStructures.Tail && e.dst_end == CausalStructures.Tail,
        skel.edges,
    )
end

@testitem "skeleton on PDAG produces UG with same skeleton" tags = [:unit, :operations] begin
    cg = PDAG(
        directed(:A, :B),
        directed(:B, :C),
        undirected(:C, :D),
        directed(:D, :E),
        node(:F),
        node(:G),
    )
    skel = skeleton(cg)
    @test skel isa UG
    @test Set(nodes(skel)) == Set(nodes(cg))
    @test all(
        e -> e.src_end == CausalStructures.Tail && e.dst_end == CausalStructures.Tail,
        skel.edges,
    )
end

# ── subgraph ──────────────────────────────────────────────────────────────────

@testitem "subgraph on DAG returns DAG" tags = [:unit, :operations] begin
    cg = DAG(directed(:A, :B), directed(:B, :C), directed(:A, :C))
    sg = subgraph(cg, [:A, :B])
    @test sg isa DAG
    @test Set(nodes(sg)) == Set([:A, :B])
    @test has_edge(sg, :A, :B)
end

@testitem "skeleton works on every graph class" tags = [:unit, :operations] begin
    adjacencies(g) = Set(Set([e.src, e.dst]) for e in skeleton(g).edges)
    expected = Set([Set([:A, :B]), Set([:B, :C])])
    graphs = [
        UG("A --- B --- C"),
        ADMG("A --> B <-> C"),
        AG("A --> B <-> C"),
        MAG("A --> B <-> C"),
        mag_to_pag(MAG("A --> B <-> C")),
        UNKNOWN("A --> B o-> C"),
    ]
    for g in graphs
        @test skeleton(g) isa UG
        @test adjacencies(g) == expected
    end

    isolated = skeleton(ADMG("A --> B, C"))
    @test Set(nodes(isolated)) == Set([:A, :B, :C])
end

@testitem "skeleton merges parallel edges and drops self-loops" tags = [:unit, :operations] begin
    skel = skeleton(ADMG("A --> B, A <-> B"))
    @test length(skel.edges) == 1
    @test has_edge(skel, :A, :B)

    # Both directions of a pair in UNKNOWN are one skeleton edge.
    @test length(skeleton(UNKNOWN("A --> B, B --> A")).edges) == 1

    loop = skeleton(UNKNOWN("A --> A, A --> B"))
    @test length(loop.edges) == 1
    @test Set(nodes(loop)) == Set([:A, :B])
    # The validating constructor accepts the result.
    @test UG(nodes(loop), loop.edges) == loop

    only_loop = skeleton(UNKNOWN("A --> A"))
    @test isempty(only_loop.edges)
    @test nodes(only_loop) == [:A]
end

@testitem "subgraph errors on a node not in the graph" tags = [:unit, :operations] begin
    cg = DAG("A --> B")
    @test_throws ArgumentError subgraph(cg, :Z)
    @test_throws ArgumentError subgraph(cg, [:A, :Z])
    @test_throws ArgumentError subgraph(ADMG("A <-> B"), [:A, :Z])
    @test isempty(nodes(subgraph(cg, Symbol[])))
end

@testitem "subgraph on CPDAG with v-structure: orphaned arrow downgrades to MPDAG" tags =
    [:unit, :operations] begin
    # V-structure: A-->B<--C, A and C not adjacent.
    # A-->B is protected by VS (C-->B, C not adj A).
    # C-->B is protected by VS (A-->B, A not adj C).
    # After removing C, A-->B has no strong protection, so it is not a valid
    # CPDAG. It is still Meek-closed, so it downgrades to a valid MPDAG.
    cpdag = CPDAG(directed(:A, :B), directed(:C, :B))
    sg = subgraph(cpdag, [:A, :B])
    @test sg isa MPDAG
    @test !(sg isa CPDAG)
    @test !is_cpdag(sg)
    @test is_mpdag(sg)
    @test has_edge(sg, :A, :B)
end

@testitem "subgraph on CPDAG: chordal undirected component stays MPDAG" tags =
    [:unit, :operations] begin
    # Undirected triangle is a valid CPDAG; the induced subgraph on two of its
    # nodes is a single undirected edge, a valid MPDAG.
    cpdag = CPDAG(undirected(:A, :B), undirected(:B, :C), undirected(:A, :C))
    sg = subgraph(cpdag, [:A, :B])
    @test sg isa MPDAG
    @test is_mpdag(sg)
    @test has_edge(sg, :A, :B) || has_edge(sg, :B, :A)
end

@testitem "subgraph on MPDAG preserves MPDAG class" tags = [:unit, :operations] begin
    # Meek rules fire on edge-presence conditions; removing nodes only removes
    # edges, so no new violation can appear.
    mpdag = MPDAG(directed(:A, :B), directed(:B, :C))
    sg = subgraph(mpdag, [:A, :B])
    @test sg isa MPDAG
end

@testitem "subgraph on MAG stays a (maximal) MAG" tags = [:unit, :operations] begin
    # Ancestry in the subgraph is a subset of ancestry in the original, so any
    # inducing path between non-adjacent vertices in the subgraph would also be
    # one in the original -- impossible in a maximal graph. So the subgraph is
    # itself maximal and stays a MAG.
    mag = MAG(directed(:A, :M), bidirected(:M, :B), directed(:A, :B))
    sg = subgraph(mag, [:A, :B])
    @test sg isa MAG
    @test is_mag(sg)
    @test has_edge(sg, :A, :B)
    @test Set(nodes(sg)) == Set([:A, :B])
end

@testitem "subgraph on MAG with bidirected edges stays a MAG" tags = [:unit, :operations] begin
    mag = MAG(bidirected(:A, :M), bidirected(:M, :B), bidirected(:A, :B))
    sg = subgraph(mag, [:A, :B])
    @test sg isa MAG
    @test is_mag(sg)
    @test has_edge(sg, :A, :B) || has_edge(sg, :B, :A)
end

@testitem "subgraph on PAG downgrades to UNKNOWN" tags = [:unit, :operations] begin
    # A o-> B, C o-> B is a valid PAG. Dropping C leaves the lone edge A o-> B,
    # whose marks are not the invariant marks of any equivalence class, so it is
    # not a realizable PAG. It is returned as UNKNOWN, preserving the marks.
    pag = PAG(partially_directed(:A, :B), partially_directed(:C, :B))
    sg = subgraph(pag, [:A, :B])
    @test sg isa UNKNOWN
    @test !(sg isa PAG)
    @test Set(nodes(sg)) == Set([:A, :B])
    @test has_edge(sg, :A, :B)
end

@testitem "subgraph on PAG: all-circle chain downgrades to UNKNOWN" tags =
    [:unit, :operations] begin
    # A o-o B o-o C is a valid PAG; the induced subgraph keeps the circle marks
    # but is returned as UNKNOWN rather than re-validated as a PAG.
    pag = PAG(partial(:A, :B), partial(:B, :C))
    sg = subgraph(pag, [:A, :B])
    @test sg isa UNKNOWN
    @test has_edge(sg, :A, :B)
end

# ── moralize ──────────────────────────────────────────────────────────────────

@testitem "moralize works on DAGs" tags = [:unit, :operations] begin
    cg = DAG(
        directed(:A, :B),
        directed(:B, :C),
        directed(:D, :C),
        directed(:E, :C),
        directed(:D, :B),
        node(:F),
        node(:G),
    )
    mg = moralize(cg)
    @test mg isa UG
    @test Set(nodes(mg)) == Set(nodes(cg))
    @test all(
        e -> e.src_end == CausalStructures.Tail && e.dst_end == CausalStructures.Tail,
        mg.edges,
    )

    has_ug_edge(cg, u, v) = has_edge(cg, u, v) || has_edge(cg, v, u)
    @test has_ug_edge(mg, :A, :B)
    @test has_ug_edge(mg, :B, :C)
    @test has_ug_edge(mg, :D, :E)
    @test has_ug_edge(mg, :B, :D)
    @test has_ug_edge(mg, :B, :E)
    @test has_ug_edge(mg, :C, :D)
    @test has_ug_edge(mg, :C, :E)
end

# NetworkX moralization tests
# https://github.com/networkx/networkx/blob/main/networkx/algorithms/tests/test_moral.py

@testitem "NetworkX moralize test 1" tags = [:unit, :operations] begin
    cg = DAG(
        directed(:A, :B),
        directed(:C, :B),
        directed(:D, :A),
        directed(:D, :E),
        directed(:F, :E),
        directed(:G, :E),
    )
    mg = moralize(cg)
    @test mg isa UG

    has_ug_edge(cg, u, v) = has_edge(cg, u, v) || has_edge(cg, v, u)
    @test has_ug_edge(mg, :A, :C)
    @test has_ug_edge(mg, :D, :F)
    @test has_ug_edge(mg, :F, :G)
    @test has_ug_edge(mg, :D, :G)
    @test !has_ug_edge(mg, :A, :E)
end

# ── latent_project ───────────────────────────────────────────────────────────

@testitem "latent_project basic confounding" tags = [:unit, :operations] begin
    dag = DAG(directed(:U, :X), directed(:U, :Y), directed(:X, :Y))
    admg = latent_project(dag, [:U])
    @test admg isa ADMG
    @test length(nodes(admg)) == 2
    @test has_edge(admg, :X, :Y)
end

@testitem "latent_project on an ADMG" tags = [:unit, :operations] begin
    # B's parent and siblings become joined to its child C.
    admg = latent_project(ADMG("A --> B, B --> C, A <-> D, B <-> E, D <-> B"), :B)
    @test admg == ADMG("A --> C, A <-> D, C <-> E + D")
    # A bidirected path through a latent is a collider and adds nothing.
    @test latent_project(ADMG("A <-> B, B <-> C"), :B) == ADMG(Set([:A, :C]), CausalEdge[])
end

@testitem "latent_project with no latents" tags = [:unit, :operations] begin
    dag = DAG(directed(:X, :Y), directed(:Y, :Z))
    admg = latent_project(dag, Symbol[])
    @test admg isa ADMG
    @test length(nodes(admg)) == 3
    @test has_edge(admg, :X, :Y)
    @test has_edge(admg, :Y, :Z)
end

@testitem "latent_project with multiple latents" tags = [:unit, :operations] begin
    dag = DAG(
        directed(:L1, :X),
        directed(:L1, :Y),
        directed(:L2, :Y),
        directed(:L2, :Z),
        directed(:X, :Y),
        directed(:Y, :Z),
    )
    admg = latent_project(dag, [:L1, :L2])
    @test admg isa ADMG
    @test length(nodes(admg)) == 3
    @test Set(nodes(admg)) == Set([:X, :Y, :Z])
end

@testitem "latent_project all nodes latent returns empty" tags = [:unit, :operations] begin
    dag = DAG(directed(:L1, :L2))
    admg = latent_project(dag, [:L1, :L2])
    @test admg isa ADMG
    @test length(nodes(admg)) == 0
end

# ── latent_project edge cases ────────────────────────────────────────────────

@testitem "latent_project rejects unknown node name" tags = [:unit, :operations] begin
    dag = DAG(directed(:X, :Y))
    @test_throws ArgumentError latent_project(dag, [:Z])
end

@testitem "latent_project rejects non-DAG graph" tags = [:unit, :operations] begin
    g_pdag = PDAG(undirected(:A, :B))
    @test_throws MethodError latent_project(g_pdag, [:A])
end

# ── exogenize ─────────────────────────────────────────────────────────────────

@testitem "exogenize makes node exogenous, adds parent-to-child edges" tags =
    [:unit, :operations] begin
    cg = DAG(directed(:A, :B), directed(:B, :C))
    g2 = exogenize(cg, [:B])
    @test isempty(parents(g2, :B))
    @test :C in children(g2, :B)  # B-->C preserved
    @test :C in children(g2, :A)  # A-->C added (A was parent of B, C was child of B)
end

@testitem "exogenize is idempotent for repeated nodes" tags = [:unit, :operations] begin
    cg = DAG(directed(:A, :B), directed(:B, :C))
    g_once = exogenize(cg, [:B])
    g_twice = exogenize(cg, [:B, :B])
    @test Set(nodes(g_once)) == Set(nodes(g_twice))
    @test length(g_once.edges) == length(g_twice.edges)
end

@testitem "exogenize rejects unknown node" tags = [:unit, :operations] begin
    cg = DAG(directed(:A, :B))
    @test_throws ArgumentError exogenize(cg, [:Z])
end

@testitem "exogenize multiple nodes" tags = [:unit, :operations] begin
    cg = DAG(directed(:A, :B), directed(:B, :C), directed(:C, :D))
    g2 = exogenize(cg, [:B, :C])
    @test isempty(parents(g2, :B))
    @test isempty(parents(g2, :C))
    @test :D in children(g2, :A)  # A-->D added via chain
end

# ── dag_from_pdag ───────────────────────────────────────

@testitem "dag_from_pdag converts a valid PDAG to a DAG" tags = [:unit, :operations] begin
    pdag = PDAG(undirected(:A, :B), undirected(:B, :C))
    dag = dag_from_pdag(pdag)
    @test dag isa DAG
    @test all(
        e -> e.src_end == CausalStructures.Tail && e.dst_end == CausalStructures.Arrow,
        dag.edges,
    )
    @test Set(nodes(dag)) == Set(nodes(pdag))
    @test length(dag.edges) == 2
end

@testitem "dag_from_pdag errors on non-extendable PDAG" tags = [:unit, :operations] begin
    # 4-cycle A-B-C-D-A: cannot be oriented into a DAG
    pdag =
        PDAG(undirected(:A, :B), undirected(:A, :D), undirected(:B, :C), undirected(:C, :D))
    @test_throws ErrorException dag_from_pdag(pdag)
end

@testitem "dag_from_pdag preserves directed edges in mixed graph" tags =
    [:unit, :operations] begin
    pdag = PDAG(directed(:A, :B), directed(:C, :B), undirected(:C, :D), undirected(:D, :A))
    dag = dag_from_pdag(pdag)
    @test dag isa DAG
    has_dir(cg, u, v) = any(e -> e.src == u && e.dst == v, cg.edges)
    @test has_dir(dag, :A, :B)
    @test has_dir(dag, :C, :B)
    @test xor(has_dir(dag, :A, :D), has_dir(dag, :D, :A))
    @test xor(has_dir(dag, :C, :D), has_dir(dag, :D, :C))
    @test length(dag.edges) == 4
end

@testitem "dag_from_pdag orients each undirected edge exactly once" tags =
    [:unit, :operations] begin
    pdag = PDAG(directed(:A, :C), directed(:B, :C), undirected(:A, :D))
    dag = dag_from_pdag(pdag)
    @test dag isa DAG
    has_dir(cg, u, v) = any(e -> e.src == u && e.dst == v, cg.edges)
    @test has_dir(dag, :A, :C)
    @test has_dir(dag, :B, :C)
    @test xor(has_dir(dag, :A, :D), has_dir(dag, :D, :A))
    @test !any(
        e -> e.src_end == CausalStructures.Tail && e.dst_end == CausalStructures.Tail,
        dag.edges,
    )
    @test length(dag.edges) == 3
end

@testitem "dag_from_pdag does not fabricate a v-structure" tags = [:unit, :operations] begin
    # V1 --> V2 --- V3, with V1 and V3 not adjacent. The only consistent
    # extension is V2 --> V3: orienting V3 --> V2 would give V2 two parents
    # (V1 and V3) that are not adjacent to each other, i.e. a new unshielded
    # collider V1 --> V2 <-- V3 not present in the input PDAG.
    pdag = PDAG(directed(:V1, :V2), undirected(:V2, :V3))
    dag = dag_from_pdag(pdag)
    has_dir(cg, u, v) = any(e -> e.src == u && e.dst == v, cg.edges)
    @test has_dir(dag, :V1, :V2)
    @test has_dir(dag, :V2, :V3)
    @test !has_dir(dag, :V3, :V2)
end

# ── meek_closure ──────────────────────────────────────────────────────────────

@testitem "meek_closure R1: orient compelled edge" tags = [:unit, :operations] begin
    # C --> B --- D, C not adjacent to D --> orient B --> D
    cg = PDAG(directed(:A, :B), directed(:C, :B), undirected(:B, :D), undirected(:A, :D))
    closed = meek_closure(cg)
    @test closed isa MPDAG
    @test :D in children(closed, :B)
    @test :B in parents(closed, :D)
    # preserved directed edges
    @test :B in children(closed, :A)
    @test :B in children(closed, :C)
end

@testitem "meek_closure R1: fires even when it creates a new unshielded collider elsewhere" tags =
    [:unit, :operations] begin
    # A --> B, B --- C, P --> C, A not adj C, P not adj B: Meek (1995)'s R1 has
    # no "no new collider" exception - it is proven never to create one for a
    # genuine CPDAG, and under background knowledge it must still fire. Orienting
    # B --> C here creates the new unshielded collider P --> C <-- B, but R1
    # must still apply.
    pdag = PDAG(directed(:A, :B), undirected(:B, :C), directed(:P, :C))
    closed = meek_closure(pdag)
    @test closed isa MPDAG
    @test :C in children(closed, :B)
end

@testitem "meek_closure R2: orient along directed path" tags = [:unit, :operations] begin
    # A --> C --> B and A --- B --> orient A --> B
    cg = PDAG(undirected(:A, :B), directed(:A, :C), directed(:C, :B))
    closed = meek_closure(cg)
    @test closed isa MPDAG
    @test :B in children(closed, :A)
    @test :B in children(closed, :C)
end

@testitem "meek_closure R4: orients through an undirected sibling's directed chain" tags =
    [:unit, :operations] begin
    # A --- B, A --- C, A --- D, C --> D --> B, C not adjacent to B: Meek
    # (1995)'s R4 needs a directed chain c --> d --> b through a's undirected
    # sibling c (here A --- C), not a directed path from a to b itself (there
    # is none: A has no directed edges at all).
    pdag = PDAG(
        undirected(:A, :B),
        undirected(:A, :C),
        undirected(:A, :D),
        directed(:C, :D),
        directed(:D, :B),
    )
    closed = meek_closure(pdag)
    @test closed isa MPDAG
    @test :B in children(closed, :A)
end

@testitem "meek_closure matches causal-learn regression" tags = [:unit, :operations] begin
    # R3 fires: B --> D (B is undirected nbr of A,C ∈ pa[D], A-C not adjacent)
    # R1 fires: D --> E (parent A of D not adjacent to E)
    # R2 fires: C --> E (C --> D --> E and C --- E)
    cg = PDAG(
        undirected(:A, :B),
        undirected(:B, :C),
        directed(:A, :D),
        directed(:C, :D),
        undirected(:B, :D),
        undirected(:D, :E),
        undirected(:C, :E),
    )
    closed = meek_closure(cg)
    @test closed isa MPDAG
    @test :D in children(closed, :B)
    @test :E in children(closed, :D)
    @test :E in children(closed, :C)
    # skeleton preserved
    has_edge_either(cg, u, v) = has_edge(cg, u, v) || has_edge(cg, v, u)
    @test has_edge_either(closed, :A, :B)
    @test has_edge_either(closed, :B, :C)
    # preserved original directed edges
    @test :D in children(closed, :A)
    @test :D in children(closed, :C)
end

# ── normalize_latent_structure ────────────────────────────────────────────────

@testitem "normalize_latent_structure drops singleton latent" tags = [:unit, :operations] begin
    # U-->X only: U has ≤1 child --> removed
    dag = DAG(directed(:U, :X))
    norm = normalize_latent_structure(dag, [:U])
    @test :U ∉ nodes(norm)
    @test :X in nodes(norm)
end

@testitem "normalize_latent_structure exogenizes then keeps latent with 2+ children" tags =
    [:unit, :operations] begin
    # A-->U-->X, U-->Y: U has 2 children --> kept; A-->X, A-->Y added by exogenize
    dag = DAG(directed(:A, :U), directed(:U, :X), directed(:U, :Y))
    norm = normalize_latent_structure(dag, [:U])
    @test :U in nodes(norm)
    @test isempty(parents(norm, :U))   # exogenized
    @test :X in children(norm, :A)
    @test :Y in children(norm, :A)
end

@testitem "normalize_latent_structure removes nested child set" tags = [:unit, :operations] begin
    # U-->{X,Y,Z}, W-->{X,Y}: W's child set ⊂ U's --> W dropped
    dag = DAG(
        directed(:U, :X),
        directed(:U, :Y),
        directed(:U, :Z),
        directed(:W, :X),
        directed(:W, :Y),
    )
    norm = normalize_latent_structure(dag, [:U, :W])
    @test :U in nodes(norm)
    @test :W ∉ nodes(norm)
end

@testitem "normalize_latent_structure rejects unknown latent" tags = [:unit, :operations] begin
    dag = DAG(directed(:X, :Y))
    @test_throws ArgumentError normalize_latent_structure(dag, [:Z])
end

@testitem "normalize_latent_structure empty latent list returns same graph" tags =
    [:unit, :operations] begin
    dag = DAG(directed(:A, :B), directed(:B, :C))
    norm = normalize_latent_structure(dag, Symbol[])
    @test Set(nodes(norm)) == Set(nodes(dag))
end

@testitem "normalize_latent_structure preserves latent_project equivalence" tags =
    [:unit, :operations] begin
    # latent_project on dag and norm should give same ADMG
    dag = DAG(directed(:A, :U), directed(:U, :X), directed(:U, :Y))
    norm = normalize_latent_structure(dag, [:U])
    admg1 = latent_project(dag, [:U])
    admg2 = latent_project(norm, [:U])
    @test Set(nodes(admg1)) == Set(nodes(admg2))
    # Both should have X<->Y (shared latent)
    @test :Y in spouses(admg1, :X)
    @test :Y in spouses(admg2, :X)
end

# ── condition_marginalize ─────────────────────────────────────────────────────

@testitem "condition_marginalize: marginalize yields bidirected edge" tags =
    [:unit, :operations] begin
    # Figure 10 (Richardson & Spirtes 2002): U-->X, U-->Y, A-->X, B-->Y
    # Marginalizing U: X<->Y added, A-->X and B-->Y preserved
    cg = DAG(directed(:U, :X), directed(:U, :Y), directed(:A, :X), directed(:B, :Y))
    mg = condition_marginalize(cg; index = [:U])
    @test mg isa AG
    @test Set(nodes(mg)) == Set([:A, :B, :X, :Y])
    has_edge_type(cg, u, v, f) = any(e -> e.src == u && e.dst == v && f(e), cg.edges)
    @test has_edge_type(mg, :A, :X, e -> CausalStructures.is_directed(e))
    @test has_edge_type(mg, :B, :Y, e -> CausalStructures.is_directed(e))
    @test any(
        e -> CausalStructures.is_bidirected(e) && Set([e.src, e.dst]) == Set([:X, :Y]),
        mg.edges,
    )
end

@testitem "condition_marginalize: conditioning removes node, keeps structure" tags =
    [:unit, :operations] begin
    # Conditioning on U: removes U from graph, remaining nodes A,B,X,Y
    cg = DAG(directed(:U, :X), directed(:U, :Y), directed(:A, :X), directed(:B, :Y))
    mg = condition_marginalize(cg; given = [:U])
    @test mg isa AG
    @test Set(nodes(mg)) == Set([:A, :B, :X, :Y])
    @test :U ∉ nodes(mg)
end

@testitem "condition_marginalize: Figure 11 conditioning on S" tags = [:unit, :operations] begin
    # Richardson & Spirtes Figure 11:
    # A-->L1-->B, L2-->B, L2-->C, B-->S, S-->D, D-->C (DAG)
    # Condition on S --> edges become undirected for nodes sharing S in anterior
    f11 = DAG(
        directed(:A, :L1),
        directed(:L1, :B),
        directed(:L2, :B),
        directed(:L2, :C),
        directed(:B, :S),
        directed(:S, :D),
        directed(:D, :C),
    )
    result = condition_marginalize(f11; given = [:S])
    @test result isa AG
    @test Set(nodes(result)) == Set([:A, :B, :C, :D, :L1, :L2])
    has_e(cg, u, v) = has_edge(cg, u, v) || has_edge(cg, v, u)
    # Undirected edges expected
    @test has_e(result, :A, :L1)
    @test has_e(result, :L1, :B)
    @test has_e(result, :L1, :L2)
    @test has_e(result, :L2, :B)
    # Directed edges expected
    @test has_edge(result, :L2, :C) || has_edge(result, :D, :C)
end

@testitem "condition_marginalize: Figure 11 marginalizing L1,L2" tags = [:unit, :operations] begin
    f11 = DAG(
        directed(:A, :L1),
        directed(:L1, :B),
        directed(:L2, :B),
        directed(:L2, :C),
        directed(:B, :S),
        directed(:S, :D),
        directed(:D, :C),
    )
    result = condition_marginalize(f11; index = [:L1, :L2])
    @test result isa AG
    @test Set(nodes(result)) == Set([:A, :B, :C, :D, :S])
    has_dir(cg, u, v) =
        any(e -> e.src == u && e.dst == v && CausalStructures.is_directed(e), cg.edges)
    @test has_dir(result, :A, :B)
    @test has_dir(result, :B, :S)
    @test has_dir(result, :S, :D)
    @test has_dir(result, :D, :C)
end

@testitem "condition_marginalize: errors on empty given/index" tags = [:unit, :operations] begin
    cg = DAG(directed(:A, :B))
    @test_throws ArgumentError condition_marginalize(cg)
end

@testitem "condition_marginalize: errors on overlapping given/index" tags =
    [:unit, :operations] begin
    cg = DAG(directed(:A, :B), directed(:B, :C))
    @test_throws ArgumentError condition_marginalize(cg; given = [:B], index = [:B])
end

@testitem "condition_marginalize: single remaining node returns empty AG" tags =
    [:unit, :operations] begin
    cg = DAG(directed(:A, :B))
    result = condition_marginalize(cg; index = [:B])
    @test result isa AG
    @test length(nodes(result)) <= 1
end

@testitem "condition_marginalize: accepts AG input" tags = [:unit, :operations] begin
    cg = AG(
        directed(:U, :X),
        directed(:U, :Y),
        directed(:A, :X),
        directed(:B, :Y),
        bidirected(:X, :Z),
    )
    mg = condition_marginalize(cg; given = [:U])
    @test mg isa AG
    @test :U ∉ nodes(mg)
end

@testitem "condition_marginalize: accepts MAG input" tags = [:unit, :operations] begin
    mag = MAG(directed(:X, :Y), directed(:X, :Z), bidirected(:Y, :Z))
    result = condition_marginalize(mag; index = [:Z])
    @test result isa AG
    @test :Z ∉ nodes(result)
    @test :X ∈ nodes(result) && :Y ∈ nodes(result)
end

@testitem "condition_marginalize: accepts ADMG input" tags = [:unit, :operations] begin
    admg = ADMG(directed(:U, :X), directed(:U, :Y), directed(:X, :Y))
    result = condition_marginalize(admg; index = [:U])
    @test result isa AG
    @test Set(nodes(result)) == Set([:X, :Y])
    @test has_edge(result, :X, :Y)
    @test CausalStructures.is_directed(only(result.edges)) && only(result.edges).src == :X
end

# ── markov_equivalent ─────────────────────────────────────────────────────

@testitem "markov_equivalent: identical DAGs are equivalent" tags = [:unit, :operations] begin
    g1 = DAG(directed(:A, :B), directed(:C, :B))
    g2 = DAG(directed(:A, :B), directed(:C, :B))
    @test markov_equivalent(g1, g2)
end

@testitem "markov_equivalent: reversed chain is equivalent" tags = [:unit, :operations] begin
    # A --> B --> C and C --> B --> A have the same skeleton and no v-structures
    g1 = DAG(directed(:A, :B), directed(:B, :C))
    g2 = DAG(directed(:C, :B), directed(:B, :A))
    @test markov_equivalent(g1, g2)
end

@testitem "markov_equivalent: fork equivalent to chain" tags = [:unit, :operations] begin
    # B --> A, B --> C (fork) vs A --> B --> C (chain) -- same skeleton, no v-structures
    fork = DAG(directed(:B, :A), directed(:B, :C))
    chain = DAG(directed(:A, :B), directed(:B, :C))
    @test markov_equivalent(fork, chain)
end

@testitem "markov_equivalent: v-structure vs chain is not equivalent" tags =
    [:unit, :operations] begin
    # A --> B <-- C (v-structure, A-C not adjacent)
    # vs A --> B --> C (chain, no v-structure)
    vstr = DAG(directed(:A, :B), directed(:C, :B))
    chain = DAG(directed(:A, :B), directed(:B, :C))
    @test !markov_equivalent(vstr, chain)
end

@testitem "markov_equivalent: different skeletons are not equivalent" tags =
    [:unit, :operations] begin
    g1 = DAG(directed(:A, :B), directed(:B, :C))
    g2 = DAG(directed(:A, :B), directed(:A, :C))
    @test !markov_equivalent(g1, g2)
end

@testitem "markov_equivalent: different node sets are not equivalent" tags =
    [:unit, :operations] begin
    g1 = DAG(directed(:A, :B))
    g2 = DAG(directed(:A, :C))
    @test !markov_equivalent(g1, g2)
end

@testitem "markov_equivalent: single-node DAGs are equivalent" tags = [:unit, :operations] begin
    g1 = DAG(node(:A))
    g2 = DAG(node(:A))
    @test markov_equivalent(g1, g2)
end

@testitem "markov_equivalent: shielded collider does not count as v-structure" tags =
    [:unit, :operations] begin
    # A --> B <-- C with A-C adjacent is shielded -- all orientations of this
    # triangle are equivalent (no v-structure distinguishes them).
    triangle_v = DAG(directed(:A, :B), directed(:C, :B), directed(:A, :C))
    triangle_c = DAG(directed(:A, :B), directed(:C, :B), directed(:C, :A))
    @test markov_equivalent(triangle_v, triangle_c)
end

@testitem "markov_equivalent: consistent with dag_to_cpdag" tags = [:unit, :operations] begin
    # Enumerate all DAGs on 3 nodes and verify: g1,g2 Markov equivalent
    # iff dag_to_cpdag gives the same edge set.
    function cpdag_edges(g)
        cp = dag_to_cpdag(g)
        Set(Set([e.src, e.dst]) => (e.src_end, e.dst_end) for e in cp.edges)
    end
    same_cpdag(g1, g2) = begin
        cp1 = dag_to_cpdag(g1)
        cp2 = dag_to_cpdag(g2)
        Set(cp1.edges) == Set(cp2.edges)
    end
    nodes3 = [:X, :Y, :Z]
    all_edges = [
        directed(:X, :Y),
        directed(:Y, :X),
        directed(:X, :Z),
        directed(:Z, :X),
        directed(:Y, :Z),
        directed(:Z, :Y),
    ]
    # Build all acyclic subsets
    dags = DAG[]
    for mask = 0:(2^6-1)
        selected = [all_edges[i] for i = 1:6 if (mask >> (i-1)) & 1 == 1]
        try
            g = DAG(selected..., node(:X), node(:Y), node(:Z))
            push!(dags, g)
        catch
        end
    end
    for i in eachindex(dags), j in eachindex(dags)
        @test markov_equivalent(dags[i], dags[j]) == same_cpdag(dags[i], dags[j])
    end
end

# ── markov_equivalent (MAGs) ───────────────────────────────────────────────

@testitem "markov_equivalent (MAG): identical MAGs are equivalent" tags =
    [:unit, :operations] begin
    # A <-> B <- C: latent confounding on A-B plus a collider at B.
    m1 = MAG(bidirected(:A, :B), directed(:C, :B))
    m2 = MAG(bidirected(:A, :B), directed(:C, :B))
    @test markov_equivalent(m1, m2)
end

@testitem "markov_equivalent (MAG): collider vs non-collider not equivalent" tags =
    [:unit, :operations] begin
    # A <-> B <-> C (collider at B, A _||_ C) vs A <-> B --> C (no collider).
    collider = MAG(bidirected(:A, :B), bidirected(:B, :C))
    noncollider = MAG(bidirected(:A, :B), directed(:B, :C))
    @test !markov_equivalent(collider, noncollider)
end

@testitem "markov_equivalent (MAG): different node sets not equivalent" tags =
    [:unit, :operations] begin
    m1 = MAG(bidirected(:A, :B))
    m2 = MAG(bidirected(:A, :C))
    @test !markov_equivalent(m1, m2)
end

@testitem "markov_equivalent (MAG): single-edge orientations are equivalent" tags =
    [:unit, :operations] begin
    # A single edge imposes no independence constraint, so A --> B and A <-> B
    # are in the same class (both have PAG A o-o B).
    @test markov_equivalent(MAG(directed(:A, :B)), MAG(bidirected(:A, :B)))
end

@testitem "markov_equivalent (MAG): same collider via different edge marks" tags =
    [:unit, :operations] begin
    # A <-> B <-> C and A --> B <-- C both have an unshielded collider at B with
    # A, C non-adjacent. The marks at A and C are not invariant, so both map to
    # the PAG A o-> B <-o C and are Markov equivalent.
    m1 = MAG(bidirected(:A, :B), bidirected(:B, :C))
    m2 = MAG(directed(:A, :B), directed(:C, :B))
    @test markov_equivalent(m1, m2)
end

@testitem "markov_equivalent (MAG): all class members are mutually equivalent" tags =
    [:unit, :operations] begin
    # Every MAG enumerate_mags returns for a PAG is in that PAG's class, so all
    # pairs must be Markov equivalent; a MAG from a different class must not be.
    pag = PAG(partial(:A, :B), partial(:B, :C))
    mags = enumerate_mags(pag)
    @test length(mags) > 1
    for i in eachindex(mags), j in eachindex(mags)
        @test markov_equivalent(mags[i], mags[j])
    end
    other = MAG(bidirected(:A, :B), bidirected(:C, :B))  # collider at B
    @test !markov_equivalent(mags[1], other)
end

@testitem "CausalEdge: symmetric edges are stored in canonical order" tags =
    [:unit, :operations] begin
    # Identical endpoint marks (--- <-> o-o) mean the same thing either way
    # round, so the endpoints are sorted and the two spellings compare equal.
    @test bidirected(:Z, :X) == bidirected(:X, :Z)
    @test undirected(:Z, :X) == undirected(:X, :Z)
    @test partial(:Z, :X) == partial(:X, :Z)
    for e in (bidirected(:Z, :X), undirected(:Z, :X), partial(:Z, :X))
        @test e.src == :X
        @test e.dst == :Z
    end

    # Equal edges hash equally, so they collapse in a Set.
    @test length(Set([bidirected(:Z, :X), bidirected(:X, :Z)])) == 1

    # Differing marks carry direction, so those edges are stored as given.
    @test directed(:Z, :X).src == :Z
    @test partially_directed(:Z, :X).src == :Z
    @test partially_undirected(:Z, :X).src == :Z
    @test directed(:Z, :X) != directed(:X, :Z)

    # The canonical order also shows up in what a graph reports back.
    g = ADMG("Z <-> X")
    @test edges(g) == [bidirected(:X, :Z)]
end

@testitem "DAG: parallel edges are rejected" tags = [:unit, :operations] begin
    @test_throws ArgumentError DAG("X --> Y, X --> Y")
    @test_throws ArgumentError UG("X --- Y, Y --- X")
    @test_throws ArgumentError ADMG("X <-> Z, Z <-> X")
    @test_throws ArgumentError PDAG("X --> Y, X --- Y")
    @test_throws ArgumentError PAG("X o-o Y, Y o-o X")

    # An ADMG may carry a directed and a bidirected edge on the same pair.
    admg = ADMG("X --> Y, X <-> Y")
    @test length(edges(admg)) == 2

    # Two directed edges in opposite directions stay a cycle error, not a
    # parallel-edge one.
    err = try
        DAG("X --> Y, Y --> X")
    catch e
        sprint(showerror, e)
    end
    @test occursin("directed cycles", err)
    @test !occursin("parallel edges", err)

    # UNKNOWN stays permissive; `is_simple` is how you ask.
    unk = UNKNOWN("X <-> Z, Z <-> X")
    @test length(edges(unk)) == 2
    @test !is_simple(unk)

    # Re-adding an existing edge is rejected too, in either spelling.
    g = ADMG("X <-> Z")
    @test_throws ArgumentError add_edges(g, bidirected(:X, :Z))
    @test_throws ArgumentError add_edges(g, bidirected(:Z, :X))
end

@testitem "constructors accept bare Symbols as isolated nodes" tags = [:unit] begin
    for T in (DAG, UG, PDAG, CPDAG, MPDAG, ADMG, AG, MAG, PAG, UNKNOWN)
        @test T(:A, :B) == T(node(:A), node(:B))
        @test nodes(T(:A)) == [:A]
    end
    @test DAG(directed(:A, :B), :C) == DAG(directed(:A, :B), node(:C))
    # A single node followed by an edge vector is items, not the (nodes, edges) form.
    @test DAG(:A, [directed(:B, :C)]) == DAG("A, B --> C")
    @test DAG(node(:A), [directed(:B, :C)]) == DAG("A, B --> C")
    @test DAG(Set([:A, :B]), [directed(:A, :B)]) == DAG("A --> B")
end

@testitem "markov_equivalent: across classes" tags = [:unit] begin
    using Random
    rng = Xoshiro(3)
    for _ = 1:100
        d1 = generate_graph(rng, 5; p = 0.4)
        d2 = generate_graph(rng, 5; p = 0.4)
        c1, c2 = dag_to_cpdag(d1), dag_to_cpdag(d2)
        @test markov_equivalent(d1, c1)
        @test markov_equivalent(c1, c2) == markov_equivalent(d1, d2)
        @test markov_equivalent(d1, c2) == markov_equivalent(d1, d2)
        @test markov_equivalent(reclass(c1, PDAG), d2) == markov_equivalent(d1, d2)
    end
    for _ = 1:100
        m1 = generate_graph(rng, 5; p = 0.4, class = MAG, latents = 2)
        m2 = generate_graph(rng, 5; p = 0.4, class = MAG, latents = 2)
        p1, p2 = mag_to_pag(m1), mag_to_pag(m2)
        @test markov_equivalent(m1, p1)
        @test markov_equivalent(p1, p2) == markov_equivalent(m1, m2)
        @test markov_equivalent(m1, p2) == markov_equivalent(m1, m2)
    end
    # A non-maximal AG is equivalent to its maximal MAG.
    ag = AG("A <-> B <-> C <-> D, B --> D, C --> A")
    @test markov_equivalent(ag, ag_to_mag(ag))
    @test markov_equivalent(ag, mag_to_pag(ag_to_mag(ag)))
    @test !markov_equivalent(DAG("A --> B --> C"), CPDAG("A --> B <-- C"))
    @test !markov_equivalent(DAG("A --> B"), CPDAG("A --- C"))  # different nodes
end
