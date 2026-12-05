# [Case Study: A Clinical Trial](@id clinical-trial-case-study)

The earlier pages used small graphs to show one idea at a time. This page works through
a larger, more realistic example from start to finish. We assume you have read
[Getting Started](@ref) and know roughly what [`id`](@ref) does from
[Causal Identification](@ref causal-identification-guide).

```@example trial
using CausalStructures
using CairoMakie
```

## The trial

Suppose we run a randomized trial of a new drug. Each patient is randomly assigned to
the drug or to placebo, and we follow them over two visits. In a perfect trial, we could
simply compare the outcomes in the two arms at the end.

Real trials aren't perfect. Some patients stop taking the drug, often because they feel
worse or get side effects. Some leave the study altogether, so we never see their final
outcome. The patients who stop or leave are usually not a random subset. A patient
who is getting sicker is more likely to drop out, and also more likely to have a bad
outcome.

We'll use these variables, where `t` is the visit (1 or 2):

- `Z` is the assigned arm.
- `L_t` is the patient's measured state, for example a lab value.
- `A_t` is whether the patient took the drug.
- `C_t` is whether the patient has left the study (censoring).
- `Y` is the outcome at the end of the trial.
- `U` is the patient's underlying health, which we can't measure.

`U` affects the lab values and the outcome. Doctors and patients can't see `U`, so their
decisions to continue the drug or leave the study depend only on the lab values and
earlier treatment.

We only record `L2` and `Y` for patients who are still in the study. So in the graph,
`C1` affects `L2` and `C2` affects `Y`. These edges mean that leaving the study stops us
from recording a value. They don't mean that leaving changes the patient's health. Here
is the graph[^1]:

```@example trial
g = DAG("""
    Z --> A1 + A2,
    U --> L1 + L2 + Y,
    L1 --> A1 + C1 + L2 + A2,
    A1 --> C1 + L2 + A2 + Y,
    L2 --> A2 + C2,
    A2 --> C2 + Y,
    C1 --> C2 + L2,
    C2 --> Y
""")
```

[^1]: The setup follows the discussion of per-protocol effects in
    [hernan2020causal](@citet), Section 22.2. Section 21.5 explains why censoring is
    treated as an intervention.

With 20 edges, the default plot is hard to read. Instead we place the nodes by hand,
with the first visit on the left and the second on the right, and add a short
description under some of them:

```@example trial
sub(x, t) = rich(x, subscript(t))
note(s) = rich(s; color = :gray50, font = :italic, fontsize = 12)

labels = Dict(
    :Z => rich("Z\n", note("assigned arm")),
    :U => rich("U\n", note("underlying health")),
    :L1 => rich(sub("L", "1"), "\n", note("measured state")),
    :A1 => rich(sub("A", "1"), "\n", note("treatment")),
    :C1 => rich(sub("C", "1"), "\n", note("censoring")),
    :L2 => sub("L", "2"),
    :A2 => sub("A", "2"),
    :C2 => sub("C", "2"),
    :Y => rich("Y\n", note("outcome")),
)

positions = Dict(
    :Z => (-1, 2), :U => (2.4, 4.2),
    :L1 => (0, 3), :A1 => (0.3, 2), :C1 => (1.3, 0.7),
    :L2 => (3, 3), :A2 => (3.3, 2), :C2 => (4.3, 0.7),
    :Y => (5.6, 2),
)

trial_plot(; kwargs...) = plot(g;
    layout = positions,
    node_labels = labels,
    node_color = :transparent,
    node_strokewidth = 0,
    node_shape = :rect,
    node_padding = 4,
    node_label_fontsize = 20,
    node_label_font = :italic,
    curvature = Dict((:Z, :A2) => -0.15, (:A1, :Y) => -0.12),
    fig_size = (900, 500),
    kwargs...,
)

trial_plot(; edge_color = :gray30)
```

We wrapped the plot in a function so we can reuse it below with different edge colors.

`U` isn't in our data, so we project it out with [`latent_project`](@ref). The result
is an [`ADMG`](@ref) over the observed variables, where `<->` edges replace the paths
through `U`. The rest of the page works with this graph:

```@example trial
lat = latent_project(g, :U)
```

## Comparing the arms

The simplest question is the *intention-to-treat* effect: what does being *assigned* the
drug do to the outcome? The arm was assigned at random, so nothing causes `Z`. If we saw
`Y` for every patient, we wouldn't need to adjust for anything:

```@example trial
is_valid_adjustment(lat, :Z, :Y, Symbol[])
```

But we only see `Y` for patients who stayed in the study. So the question we can
actually ask is what the outcome would be if we assigned an arm and nobody left. That's
a joint intervention on `Z`, `C1`, and `C2`, and now no adjustment set works:

```@example trial
adjustment_set(lat, [:Z, :C1, :C2], :Y) === nothing
```

The problem is that the patients who leave are not a random subset. Sicker patients
have worse lab values, which makes them more likely to leave. They are also more likely
to have a bad outcome. The red edges show this path:

```@example trial
bias = [(:L1, :C1), (:U, :L1), (:U, :Y)]
trial_plot(;
    edge_color = Dict(bias => :crimson, :default => :gray75),
    linewidth = Dict(bias => 2.5, :default => 1.5),
)
```

So the patients who stay are healthier than their arm as a whole. Randomization doesn't
help here, because the problem happens *after* randomization.

The `id` algorithm can still find the effect. We pass `prune = true` so that it leaves
out variables the formula doesn't need:

```@example trial
id(lat, [:Z, :C1, :C2], :Y; prune = true)
```

The formula conditions on `C1` and `C2`. We evaluate it at "stayed in the study", so
every term only involves patients we actually observe. The sums over the lab values and
treatments correct for which patients stayed.

## What if everyone took the drug?

Often the more useful question is what would happen if every patient took the drug at
both visits and nobody left the study. This is the *per-protocol* effect. In graph terms
it's a joint intervention on `A1`, `A2`, `C1`, and `C2`.

Can we find it by adjustment? The path `A2 <-- L2 <-- U --> Y` confounds the second
treatment, so we have to adjust for `L2`. But `L2` is affected by both `A1` and `U`.
Adjusting for it opens the path `A1 --> L2 <-- U --> Y`, which biases the effect of the
first treatment. No adjustment set works:

```@example trial
adjustment_set(lat, [:A1, :A2], :Y) === nothing
```

This is the same situation as the time-varying treatment in
[General identification](@ref general-identification). Again, `id` still finds the
effect:

```@example trial
x = [:A1, :A2, :C1, :C2]
id(lat, x, :Y; prune = true)
```

This is the g-formula for treatments over time. For each value of `L1`, it gives the
distribution of `L2` under the drug. It averages the outcome over `L2`, and then over
how common each value of `L1` is.

As before, the formula conditions on `C1` and `C2`, so we can estimate the
per-protocol effect from the patients who stayed in the study.

## What if we can't measure the lab values?

Everything above relies on measuring `L1` and `L2`. In practice, the lab values that
drive treatment decisions may not all be recorded. We can see what happens without them
by projecting them out of the graph as well:

```@example trial
lat2 = latent_project(g, [:U, :L1, :L2])
```

Now the per-protocol effect can't be identified:

```@example trial
id(lat2, x, :Y) === nothing
```

Neither can the intention-to-treat effect, because we can no longer correct for which
patients left the study:

```@example trial
id(lat2, [:Z, :C1, :C2], :Y) === nothing
```

So the lab values are needed for identification, not just for precision. Without them,
no amount of data on the other variables tells us what would have happened if everyone
had taken the drug.
