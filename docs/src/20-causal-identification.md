# [Causal Identification](@id causal-identification-guide)

This guide expands on the [Getting Started](@ref) tutorial with more advanced identification techniques.

```@example id
using CausalStructures
using CairoMakie
using Sugiyama
```

## Adjustment strategies

A graph usually has many valid adjustment sets, so which one should you use? They all
remove confounding bias, but they can differ a lot in how *precise* the resulting
estimate is. [`adjustment_set`](@ref) supports three strategies for picking one.
Let's compare them on Figure 6.5 of [peters2017elements](@citet), a DAG with
several confounders and mediators:

```@example id
dag = DAG(
    "C --> X, A --> X + K, X --> F + D, K --> Y, D --> Y + G, Y --> H")
plot(dag)
```

The `:parents` strategy adjusts for all parents of `X`. In a DAG this is valid whenever `Y` isn't itself a parent of `X`,
and you only need to know the parents of `X`, not the whole graph:

```@example id
adjustment_set(dag, :X, :Y; type = :parents)
```

The `:backdoor` strategy uses Pearl's backdoor criterion to find a set that blocks
every confounding path:

```@example id
adjustment_set(dag, :X, :Y; type = :backdoor)
```

The `:optimal` strategy, which is the default, returns the O-set: the valid set that
gives the smallest asymptotic variance of the effect estimate
[henckel2022graphical](@cite):

```@example id
adjustment_set(dag, :X, :Y; type = :optimal)
```

All three answers are valid, but they differ in precision. `C` only affects `Y` through
`X`, so adjusting for it removes useful variation in `X` without removing any bias, which
makes the estimate *less* precise. `A` blocks the backdoor path `X <-- A --> K --> Y`
at the `X` end, while `K` blocks it at the `Y` end. Being closer to `Y`, `K` also
explains some of the noise in `Y`, which makes the estimate *more* precise. Unless you
have a reason to prefer another set (for example, `K` wasn't measured), use the default.

## Minimal separator

A DAG implies conditional independences that you can test in your data, which is one
way to check whether the graph is plausible. To test that two variables are
independent, you first need a set to condition on that d-separates them. Measuring
variables costs money, so you'd usually like the smallest such set.
[`minimal_separator`](@ref) finds one:

```@example id
minimal_separator(dag, :X, :Y)
```

`A` blocks the backdoor path, and `D` blocks the causal path `X --> D --> Y`. (This is
a separator, not an adjustment set, so blocking the causal path is exactly what we want
here.)

If only some variables are available in your dataset, the `restrict` keyword limits the
search to those:

```@example id
minimal_separator(dag, :X, :Y; restrict = [:D, :K])
```

The `include` keyword forces certain variables to always be in the result:

```@example id
minimal_separator(dag, :X, :Y; include = :K)
```

## Frontdoor adjustment

So far we could always measure the confounders. Often we can't. The classic example
asks whether smoking (`X`) causes cancer (`Y`). A skeptic might argue that some unknown
genetic factor (`U`) causes both the urge to smoke and cancer. We can't measure `U`, so
we can't adjust for it, and the backdoor criterion doesn't apply.

Suppose, though, that smoking only causes cancer through the tar (`M`) it deposits in
the lungs, and that the genetic factor doesn't affect tar directly:

```@example id
dag2 = DAG("U --> X + Y, X --> M --> Y")
pos2 = Dict(:U => (1, 1), :X => (0, 0), :M => (1, 0), :Y => (2, 0))
plot(dag2; layout = pos2)
```

The mediator `M` is a descendant of `X`, so adjusting for it violates the
backdoor criterion:

```@example id
is_valid_backdoor(dag2, :X, :Y, :M)
```

However, `M` intercepts every causal path from `X` to `Y` and is itself
unconfounded; this is exactly the *frontdoor criterion*:

```@example id
is_valid_frontdoor(dag2, :X, :Y, :M)
```

[`frontdoor_set`](@ref) finds such a set for us:

```@example id
frontdoor_set(dag2, :X, :Y)
```

The idea is to estimate the effect in two unconfounded steps, smoking --> tar and
tar --> cancer, and chain them together. We'll see the resulting formula in
[General identification](@ref general-identification) below.

## Instrumental variables

When hidden confounders block backdoor adjustment and no suitable mediator exists
for the frontdoor criterion, an *instrumental variable* (IV) can still identify the causal effect. An instrument `Z` must satisfy two conditions: it must be associated with the treatment `X` (relevance), and it can only affect the
outcome `Y` through `X` (exclusion restriction).

A common example is a randomized encouragement: to study whether exercise (`X`)
improves health (`Y`), we randomly send half of the participants a reminder (`Z`) to
exercise. Unmeasured lifestyle factors (`U`) still confound exercise and health, but the
reminder was assigned at random and can only affect health by changing how much people
exercise:

```@example id
dag3 = DAG("U --> X + Y, Z --> X --> Y")
pos3 = Dict(:Z => (0, 0), :X => (1, 0), :Y => (2, 0), :U => (1.5, 1))
plot(dag3; layout = pos3)
```

Without a mediator, the frontdoor criterion cannot apply here:

```@example id
is_valid_frontdoor(dag3, :X, :Y, :Z)
```

However, `Z` is a valid instrument since it is d-connected to `X`, and d-separated from
`Y` once the causal edge `X --> Y` is removed, so it can only affect `Y` through `X`:

```@example id
is_valid_iv(dag3, :X, :Y, :Z)
```

An instrument may also only be valid conditionally on a set `W`. Here `W` confounds `Z`
and `Y`, so `Z` is an instrument only once we condition on `W`:

```@example id
dag4 = DAG("W --> Z + Y, Z --> X --> Y, U --> X + Y")
pos4 = Dict(:W => (1, 1), :Z => (0, 0), :X => (1, 0), :Y => (2, 0), :U => (1.5, -1))
plot(dag4; layout = pos4)
```

```@example id
is_valid_iv(dag4, :X, :Y, :Z), is_valid_iv(dag4, :X, :Y, :Z, :W)
```

## ADMG adjustment

In an ADMG (Acyclic Directed Mixed Graph), bidirected edges `<->` represent
hidden common causes directly, without explicitly keeping the unobserved nodes in
the graph. An ADMG arises naturally by projecting unobserved variables out of a
DAG via [`latent_project`](@ref). Let's project `U` out of `dag3`:

```@example id
admg = latent_project(dag3, :U)
plot(admg; layout = pos3)
```

Removing `U` introduces `X <-> Y`, which captures its confounding effect. The functions discussed above also
work on ADMGs, e.g.:

```@example id
is_valid_iv(admg, :X, :Y, :Z)
```

## [General identification](@id general-identification)

The methods discussed above are each sufficient, not necessary. CausalStructures
also implements the ID algorithm of [shpitser2008complete](@citet) and returns the
estimand as an [`Estimand`](@ref).

On a graph with an observed confounder, it recovers the familiar g-formula:

```@example id
dag5 = DAG("Z --> X + Y, X --> Y")
id(dag5, :X, :Y)
```

Unlike the criteria above, `id` also works when no adjustment set exists at all.
Recall the front-door graph from before, where `U` is an unobserved confounder
of `X` and `Y`, and `M` mediates the effect of `X` on `Y`:

```@example id
plot(dag2; layout = pos2)
```

Projecting `U` out gives an ADMG with no valid adjustment set, yet `id` still
identifies the effect through the mediator:

```@example id
admg2 = latent_project(dag2, :U)
id(admg2, :X, :Y)
```

which is the standard front-door adjustment formula. The primed `X'` is a summation
index distinct from the intervened value of `X`, following the usual convention.

Another case without an adjustment set is a time-varying treatment. Here `A0`
and `A1` are treatments at two time points, and `L1` is affected by `A0` and
affects `A1`:

```@example id
dag6 = DAG("L0 --> A0 + L1 + Y, A0 --> L1 + A1 + Y, L1 --> A1 + Y, A1 --> Y")
plot(dag6)
```

`L1` confounds the effect of `A1`, but is also a mediator of `A0`, so no
adjustment set exists for the joint effect of `A0` and `A1`:

```@example id
adjustment_set(dag6, [:A0, :A1], :Y) === nothing
```

`id` returns the g-formula for time-varying treatments:

```@example id
id(dag6, [:A0, :A1], :Y)
```

For a larger example with censoring, see
[Case Study: A Clinical Trial](@ref clinical-trial-case-study).

`id` can also detect non-identifiability. Recall the instrument graph from before,
with `U` projected out:

```@example id
plot(admg; layout = pos3)
```

Here the causal effect cannot be identified:

```@example id
id(admg, :X, :Y) === nothing
```

[`idc`](@ref) extends [`id`](@ref) to conditional effects ``P(y \mid do(x), z)``:

```@example id
idc(admg2, :X, :Y; given = :M)
```

### Simpler formulas

The formula from `id` can mention variables that the effect does not need. Here
the front-door graph has an extra cause `W` of `X`, and `W` ends up in the
formula:

```@example id
admg4 = ADMG("W --> X, X --> M, M --> Y, X <-> Y")
id(admg4, :X, :Y)
```

With `prune = true`, `id` first removes such variables using the pruning steps
of [tikka2018enhancing](@citet). This gives back the front-door formula:

```@example id
id(admg4, :X, :Y; prune = true)
```

Both formulas give the same effect. `idc` takes the same keyword.

### Working with the result

The result is an immutable [`Estimand`](@ref) expression tree, tagged by
`kind` (`:prob`, `:marginal`, `:product`, or `:quotient`), so it can be
inspected or transformed programmatically:

```@example id
e = id(dag5, :X, :Y)
(e.kind, e.vars, [t.kind for t in e.terms[1].terms])
```
