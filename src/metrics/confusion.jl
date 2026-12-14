# Adjacency confusion matrix and the rates derived from it, plus the exact test of
# skeleton fit under random guessing (Petersen 2025, Sec. 3-5).

_ratio(a, b) = b == 0 ? 1.0 : a / b

function _confusion_rates(tp, fp, fn, tn)
    precision = _ratio(tp, tp + fp)
    npv = _ratio(tn, tn + fn)
    return (
        precision = precision,
        recall = _ratio(tp, tp + fn),
        specificity = _ratio(tn, tn + fp),
        npv = npv,
        false_discovery_rate = 1 - precision,
        false_omission_rate = 1 - npv,
        f1 = _ratio(2tp, 2tp + fp + fn),
        g1 = _ratio(2tn, 2tn + fp + fn),
    )
end

function _adjacency_confusion(cg_true::CausalGraph, cg_guess::CausalGraph)
    node_set = _check_same_nodes(cg_true, cg_guess)
    adj_true, adj_guess = keys(_pair_marks(cg_true)), keys(_pair_marks(cg_guess))
    tp = count(in(adj_true), adj_guess)
    fp = length(adj_guess) - tp
    fn = length(adj_true) - tp
    tn = _max_pairs(length(node_set)) - tp - fp - fn
    return (tp = tp, fp = fp, fn = fn, tn = tn)
end

# Each pair adjacent in both graphs gives two cases, its endpoints. An endpoint is
# positive when one of the pair's edges has an arrowhead there.
function _arrowhead_confusion(cg_true::CausalGraph, cg_guess::CausalGraph)
    _check_same_nodes(cg_true, cg_guess)
    marks_true = _pair_marks(cg_true)
    tp = fp = fn = tn = 0
    for (pair, pair_guess) in _pair_marks(cg_guess)
        pair_true = get(marks_true, pair, nothing)
        pair_true === nothing && continue
        for i = 1:2
            t = any(ms -> ms[i] == Arrow, pair_true)
            g = any(ms -> ms[i] == Arrow, pair_guess)
            tp += t & g
            fp += !t & g
            fn += t & !g
            tn += !t & !g
        end
    end
    return (tp = tp, fp = fp, fn = fn, tn = tn)
end

"""
    confusion(cg_true::CausalGraph, cg_guess::CausalGraph; type::Symbol = :adjacency)
        -> NamedTuple

Confusion matrix of `cg_guess` against `cg_true`. The graphs must have the same node
set; they may be of different graph classes.

With `type = :adjacency`, each node pair counts once. It is a true positive if it is
adjacent in both graphs, a false positive if only in `cg_guess`, a false negative if
only in `cg_true`, and a true negative if in neither. Edge type and orientation are
ignored, as in [`hd`](@ref).

With `type = :arrowhead` [andrews2019learning](@cite), only pairs adjacent in both
graphs count, once for each of their two endpoints. An endpoint is a true positive
if both graphs have an arrowhead there, a false positive if only `cg_guess` has one,
a false negative if only `cg_true` has one, and a true negative if neither has. A
circle mark is not an arrowhead. If a pair has two edges, such as
`A --> B` and `A <-> B` in an [`ADMG`](@ref), an endpoint has an arrowhead if either
edge has one there.

# Arguments
- `cg_true::CausalGraph`: the true graph.
- `cg_guess::CausalGraph`: the estimated graph.

# Keywords
- `type::Symbol = :adjacency`: `:adjacency` or `:arrowhead`.

# Returns
A `NamedTuple` `(tp, fp, fn, tn)`.

# Examples

```jldoctest
julia> confusion(DAG("A --> B --> C"), DAG("A --> B, C"))
(tp = 1, fp = 0, fn = 1, tn = 1)

julia> confusion(DAG("A --> B"), ADMG("A <-> B"))
(tp = 1, fp = 0, fn = 0, tn = 0)

julia> confusion(DAG("A --> B"), ADMG("A <-> B"); type = :arrowhead)
(tp = 1, fp = 1, fn = 0, tn = 0)

julia> confusion(DAG("A --> C <-- B"), PAG("A o-> C <-o B"); type = :arrowhead)
(tp = 2, fp = 0, fn = 0, tn = 2)
```

# References

- [andrews2019learning](@citet)
"""
function confusion(cg_true::CausalGraph, cg_guess::CausalGraph; type::Symbol = :adjacency)
    type === :adjacency && return _adjacency_confusion(cg_true, cg_guess)
    type === :arrowhead && return _arrowhead_confusion(cg_true, cg_guess)
    throw(
        ArgumentError("Unknown confusion type :$type (expected :adjacency or :arrowhead)"),
    )
end

"""
    confusion_metrics(cg_true::CausalGraph, cg_guess::CausalGraph;
        type::Symbol = :adjacency) -> NamedTuple

Rates from the [`confusion`](@ref) matrix of `cg_guess` against `cg_true`.
A rate with a zero denominator is `1.0`, except the false discovery and false
omission rates, which are one minus the precision and the NPV. To compare
adjacencies with random guessing, see [`skeleton_fit_test`](@ref).

# Arguments
- `cg_true::CausalGraph`: the true graph.
- `cg_guess::CausalGraph`: the estimated graph.

# Keywords
- `type::Symbol = :adjacency`: the cases to count, as in [`confusion`](@ref).

# Returns
A `NamedTuple` with the fields `precision`, `recall`, `specificity`, `npv`,
`false_discovery_rate`, `false_omission_rate`, `f1` and `g1`. The negative
predictive value `npv` is `tn / (tn + fn)`, and the G1 score
[petersen2022causal](@cite) is `2tn / (2tn + fp + fn)`, the F1 score for negatives.

# Examples

```jldoctest
julia> m = confusion_metrics(DAG("A --> B --> C"), DAG("A --> B, C"));

julia> m.precision, m.recall
(1.0, 0.5)

julia> m.f1
0.6666666666666666

julia> a = confusion_metrics(DAG("A --> B --> C"), DAG("A --> B <-- C"); type = :arrowhead);

julia> a.precision, a.recall
(0.5, 0.5)
```

# References

- [petersen2022causal](@citet)
"""
function confusion_metrics(
    cg_true::CausalGraph,
    cg_guess::CausalGraph;
    type::Symbol = :adjacency,
)
    tp, fp, fn, tn = confusion(cg_true, cg_guess; type = type)
    return _confusion_rates(tp, fp, fn, tn)
end

# Probability mass of HyperGeom(N, K, n), the number of marked items among n drawn
# without replacement from N items of which K are marked. Returns the lowest value of
# the support and the masses from there up. Computed in log space, since the binomial
# coefficients overflow for large graphs.
function _hypergeometric_pmf(N::Int, K::Int, n::Int)
    lo, hi = max(0, n + K - N), min(K, n)
    logw = zeros(hi - lo + 1)
    for k = lo:(hi-1)
        logw[k-lo+2] =
            logw[k-lo+1] + log(K - k) + log(n - k) - log(k + 1) - log(N - K - n + k + 1)
    end
    w = exp.(logw .- maximum(logw))
    return lo, w ./ sum(w)
end

function _hypergeometric_quantile(lo::Int, w::Vector{Float64}, q::Float64)
    cdf = 0.0
    for (i, p) in pairs(w)
        cdf += p
        cdf >= q && return lo + i - 1
    end
    return lo + length(w) - 1
end

"""
    skeleton_fit_test(cg_true::CausalGraph, cg_guess::CausalGraph; level::Real = 0.95)
        -> NamedTuple

Exact test of overall skeleton fit [petersen2025negative](@cite). It tests whether
`cg_guess` beats placing the same number of edges uniformly at random. Under that null,
the number of true positives is `HyperGeom(m, m_true, m_guess)`, with `m` the number
of node pairs and `m_true`, `m_guess` the edge counts. The test is conservative,
since the distribution is discrete.

# Arguments
- `cg_true::CausalGraph`: the true graph.
- `cg_guess::CausalGraph`: the estimated graph.

# Keywords
- `level::Real = 0.95`: the coverage of the intervals.

# Returns
A `NamedTuple` with the fields

- `p_value`: `P(X >= tp)` for `X ~ HyperGeom(m, m_true, m_guess)`.
- `observed`: `tp` and the [`confusion_metrics`](@ref) rates of `cg_guess`.
- `expected`, `lower`, `upper`: the same fields under random guessing, as the
  expected value and the central interval with coverage `level`.

# Examples

```jldoctest
julia> t = skeleton_fit_test(DAG("A --> B --> C --> D"), DAG("A --> B --> C, D"));

julia> round(t.p_value; digits = 3)
0.2

julia> t.expected.precision, t.expected.recall
(0.5, 0.3333333333333333)

julia> t.lower.precision, t.upper.precision
(0.0, 1.0)
```

# References

- [petersen2025negative](@citet)
"""
function skeleton_fit_test(cg_true::CausalGraph, cg_guess::CausalGraph; level::Real = 0.95)
    0 < level < 1 ||
        throw(ArgumentError("level must be strictly between 0 and 1, got $level"))
    tp, fp, fn, tn = confusion(cg_true, cg_guess)
    m_true, m_guess = tp + fn, tp + fp
    m = m_true + m_guess - tp + tn
    # Rates of a graph with m_guess edges and t true positives.
    row(t) = merge(
        (tp = t,),
        _confusion_rates(t, m_guess - t, m_true - t, m - m_true - m_guess + t),
    )

    lo, w = _hypergeometric_pmf(m, m_true, m_guess)
    p_value = min(sum(@view w[(max(tp-lo, 0)+1):end]), 1.0)
    expected_tp = m == 0 ? 0.0 : m_guess * m_true / m
    q_lower = _hypergeometric_quantile(lo, w, Float64((1 - level) / 2))
    q_upper = _hypergeometric_quantile(lo, w, Float64((1 + level) / 2))
    # The false discovery and false omission rates decrease with tp.
    lower = map(min, row(q_lower), row(q_upper))
    upper = map(max, row(q_lower), row(q_upper))
    return (
        p_value = p_value,
        observed = row(tp),
        expected = row(expected_tp),
        lower = lower,
        upper = upper,
    )
end
