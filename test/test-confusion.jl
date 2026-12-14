@testitem "confusion requires matching node sets" tags = [:unit, :metrics] begin
    @test_throws ArgumentError confusion(DAG("A --> B"), DAG("A --> B --> C"))
    @test_throws ArgumentError confusion_metrics(DAG("A --> B"), DAG("A --> B --> C"))
    @test_throws ArgumentError skeleton_fit_test(DAG("A --> B"), DAG("A --> B --> C"))
end

@testitem "confusion counts node pairs" tags = [:unit, :metrics] begin
    g_true = DAG("A --> B --> C --> D")
    g_guess = DAG("A --> B, A --> C, D")
    @test confusion(g_true, g_guess) == (tp = 1, fp = 1, fn = 2, tn = 2)
    @test confusion(g_true, g_true) == (tp = 3, fp = 0, fn = 0, tn = 3)
end

@testitem "confusion ignores edge type, orientation and self-loops" tags = [:unit, :metrics] begin
    @test confusion(DAG("A --> B"), DAG("B --> A")) == (tp = 1, fp = 0, fn = 0, tn = 0)
    @test confusion(DAG("A --> B"), ADMG("A <-> B")) == (tp = 1, fp = 0, fn = 0, tn = 0)
    @test confusion(DAG("A --> B, C"), PAG("A o-o B, C")) ==
          (tp = 1, fp = 0, fn = 0, tn = 2)
    # A pair with two edges counts once.
    @test confusion(ADMG("A --> B, A <-> B, C"), DAG("A --> B, C")) ==
          (tp = 1, fp = 0, fn = 0, tn = 2)
    @test confusion(UNKNOWN("A --> A, B"), UNKNOWN("A, B")) ==
          (tp = 0, fp = 0, fn = 0, tn = 1)
end

@testitem "confusion_metrics rates" tags = [:unit, :metrics] begin
    # tp = 1, fp = 1, fn = 2, tn = 2
    m = confusion_metrics(DAG("A --> B --> C --> D"), DAG("A --> B, A --> C, D"))
    @test m.precision == 1 / 2
    @test m.recall == 1 / 3
    @test m.specificity == 2 / 3
    @test m.npv == 1 / 2
    @test m.false_discovery_rate == 1 / 2
    @test m.false_omission_rate == 1 / 2
    @test m.f1 == 2 / 5
    @test m.g1 == 4 / 7
end

@testitem "confusion_metrics zero denominators" tags = [:unit, :metrics] begin
    # The guess has no edges: precision is 1 by convention.
    m = confusion_metrics(DAG("A --> B, C"), DAG("A, B, C"))
    @test m.precision == 1.0
    @test m.false_discovery_rate == 0.0
    @test m.recall == 0.0
    # Complete truth and guess: no negatives at all.
    g = DAG("A --> B --> C, A --> C")
    m = confusion_metrics(g, g)
    @test all(==(1.0), (m.precision, m.recall, m.specificity, m.npv, m.f1, m.g1))
    @test m.false_omission_rate == 0.0
    # Fewer than two nodes.
    m = confusion_metrics(DAG("A"), DAG("A"))
    @test all(==(1.0), (m.precision, m.recall, m.specificity, m.npv, m.f1, m.g1))
end

@testitem "hypergeometric matches Petersen 2025" tags = [:unit, :metrics] begin
    # Sec. 4.1: m = 10, m_true = 8, m_guess = 7 gives quantiles 5, 6, 7.
    lo, w = CausalStructures._hypergeometric_pmf(10, 8, 7)
    @test lo == 5
    @test w ≈ [56, 56, 8] ./ 120
    @test [
        CausalStructures._hypergeometric_quantile(lo, w, q) for q in (0.025, 0.5, 0.975)
    ] == [5, 6, 7]
    # Sec. 5.1: tp = 10 under HyperGeom(231, 30, 30) gives p = 0.002.
    lo, w = CausalStructures._hypergeometric_pmf(231, 30, 30)
    @test sum(w) ≈ 1
    @test round(sum(w[(10-lo+1):end]); digits = 3) == 0.002
end

@testitem "skeleton_fit_test" tags = [:unit, :metrics] begin
    # m = 6, m_true = 3, m_guess = 2, tp = 2; P(X >= 2) = 3/15.
    t = skeleton_fit_test(DAG("A --> B --> C --> D"), DAG("A --> B --> C, D"))
    @test t.p_value ≈ 1 / 5
    @test t.observed == merge(
        (tp = 2,),
        confusion_metrics(DAG("A --> B --> C --> D"), DAG("A --> B --> C, D")),
    )
    @test t.expected.tp ≈ 1
    @test t.expected.precision ≈ 1 / 2
    @test t.expected.recall ≈ 1 / 3
    @test t.expected.f1 ≈ 2 / 5
    @test t.expected.npv ≈ 1 / 2
    @test t.expected.specificity ≈ 2 / 3
    @test (t.lower.tp, t.upper.tp) == (0, 2)
    @test (t.lower.precision, t.upper.precision) == (0.0, 1.0)
    # Rates that decrease with tp have their bounds swapped.
    @test (t.lower.false_discovery_rate, t.upper.false_discovery_rate) == (0.0, 1.0)
    @test all(t.lower[k] <= t.expected[k] <= t.upper[k] for k in keys(t.expected))
end

@testitem "skeleton_fit_test edge cases" tags = [:unit, :metrics] begin
    @test_throws ArgumentError skeleton_fit_test(DAG("A --> B"), DAG("A --> B"); level = 1)
    @test_throws ArgumentError skeleton_fit_test(DAG("A --> B"), DAG("A --> B"); level = 0)
    # Fewer than two nodes.
    t = skeleton_fit_test(DAG("A"), DAG("A"))
    @test t.p_value == 1.0
    @test t.expected.tp == 0.0
    # An empty guess always has p = 1.
    @test skeleton_fit_test(DAG("A --> B --> C"), DAG("A, B, C")).p_value ≈ 1
    # A complete guess matches every random guess.
    @test skeleton_fit_test(DAG("A --> B, C"), DAG("A --> B --> C, A --> C")).p_value ≈ 1
    # A Rational level works.
    @test skeleton_fit_test(DAG("A --> B, C"), DAG("A --> B, C"); level = 9 // 10).p_value ≈
          1 / 3
end

@testitem "confusion arrowhead" tags = [:unit, :metrics] begin
    g_true = DAG("A --> B --> C, A --> D")
    # A --> B correct, B --> C reversed, A --> D undirected, C --- D only in the guess.
    g_guess = PDAG("A --> B, C --> B, A --- D, C --- D")
    @test confusion(g_true, g_guess; type = :arrowhead) == (tp = 1, fp = 1, fn = 2, tn = 2)
    @test confusion(g_true, g_true; type = :arrowhead) == (tp = 3, fp = 0, fn = 0, tn = 3)
    # Pairs adjacent in only one graph give no cases.
    @test confusion(DAG("A --> B, C"), DAG("A, B --> C"); type = :arrowhead) ==
          (tp = 0, fp = 0, fn = 0, tn = 0)
end

@testitem "confusion arrowhead with circles" tags = [:unit, :metrics] begin
    # A circle is not an arrowhead.
    collider = DAG("A --> C <-- B")
    @test confusion(collider, PAG("A o-> C <-o B"); type = :arrowhead) ==
          (tp = 2, fp = 0, fn = 0, tn = 2)
    @test confusion(PAG("A o-o B"), DAG("A --> B"); type = :arrowhead) ==
          (tp = 0, fp = 1, fn = 0, tn = 1)
    m = confusion_metrics(DAG("A --> B"), PAG("A o-o B"); type = :arrowhead)
    @test (m.precision, m.recall) == (1.0, 0.0)
end

@testitem "confusion arrowhead with two-edge ADMG pairs" tags = [:unit, :metrics] begin
    bow = ADMG("A --> B, A <-> B")
    # Both endpoints have an arrowhead, from A <-> B.
    @test confusion(DAG("A --> B"), bow; type = :arrowhead) ==
          (tp = 1, fp = 1, fn = 0, tn = 0)
    @test confusion(bow, bow; type = :arrowhead) == (tp = 2, fp = 0, fn = 0, tn = 0)
end
