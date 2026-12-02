# [Why Causal Graphs?](@id why-causal-graphs)

This page is a gentle introduction to what causal graphs are and why they are worth
drawing. If you already know your way around DAGs, confounders, and adjustment, you can
skip ahead to [Getting Started](@ref), which is a faster tour of the package.

We assume that you can read Julia code and know what a linear regression is. You don't
need any prior knowledge of causal inference.

## A question about coffee

Most mornings I drink coffee, and I'd like to know whether it actually makes me more
productive. So suppose I write down, every day, how much coffee I drank and how much
work I got done. With enough days of data, can I answer the question?

Let's make this concrete by simulating some data. To make the example interesting,
we'll put one more thing into the world: how well I slept. A bad night's sleep makes me
reach for more coffee, and it also makes me get less work done, regardless of the
coffee. Coffee itself has a small genuine benefit: one extra unit of coffee adds `0.3`
to my work.

```@example why
using StableRNGs  # A random number generator that gives the same draws on every Julia version.

rng = StableRNG(1405)
n = 365  # one year of data

sleep_quality = randn(rng, n)
coffee = -0.8 .* sleep_quality .+ randn(rng, n)                   # bad sleep -> more coffee
work = 0.3 .* coffee .+ sleep_quality .+ randn(rng, n)            # the true effect is 0.3
nothing # hide
```

Because we wrote the simulation ourselves, we know the right answer: `0.3`. In real life
we wouldn't, and that is the whole difficulty.

## The naive answer is wrong

The obvious thing to try is to regress work on coffee and read off the slope.
We'll write a tiny helper that fits a linear regression with an intercept and returns
the coefficient of the first covariate:

```@example why
using LinearAlgebra

slope(y, xs...) = round((hcat(ones(length(y)), xs...) \ y)[2]; digits = 2)

slope(work, coffee)
```

That's not just a bit off. It has the wrong *sign*. Taken at face value, the data say
that coffee makes me get *less* work done!

The reason is sleep. On days I slept badly, I drank more coffee *and* got less work
done, so in the raw data coffee and little work go together. Sleep is a *confounder*: a
common cause of both the treatment (coffee) and the outcome (work).

If we include sleep in the regression, we compare days with similar sleep, and the
confounding goes away:

```@example why
slope(work, coffee, sleep_quality)
```

That's close to the true `0.3`. With only a year of data we can't expect it to be exact,
but at least it has the right sign now! Including sleep in the regression is called
*adjusting* for it.

## So should I just adjust for everything?

At this point you might reasonably conclude that the lesson is "include every variable
you have". Let's test that. Suppose I also record my mood at the end of the day. Coffee
lifts my mood a little, and so does getting a lot of work done:

```@example why
mood = 0.5 .* coffee .+ 0.7 .* work .+ randn(rng, n)

slope(work, coffee, sleep_quality, mood)
```

Adding one more variable has almost erased the effect. Mood is a *collider*: it is
caused by both coffee and work. Once we compare only days with the same mood, a
high-coffee day must have been a day with less work done (otherwise my mood would have
been higher), so coffee and work look unrelated.

So adjusting for too little is wrong, and adjusting for too much is also wrong. Which
variables to adjust for depends on how the variables cause each other. That is
exactly what a causal graph writes down.

## Drawing the graph

The simplest kind of causal graph is a *causal DAG* (directed acyclic graph). It has one
node per variable and an arrow `A --> B` whenever `A` is a direct cause of `B`, relative
to the other variables in the graph. *Directed* means that every edge is an arrow, and
*acyclic* means that following the arrows never leads back to where you started:
nothing causes itself, even indirectly.[^cycles]

[^cycles]: Causes happen before their effects, so a cycle `A --> B --> A` would mean that
    `A` happens before itself. But what about feedback loops? Coffee keeps me up at
    night, and a bad night makes me drink more coffee the next day. That isn't a cycle
    once time is included: today's coffee affects tonight's sleep, which affects
    tomorrow's coffee. Each variable gets one node per time point, e.g.
    `coffee_monday --> sleep_monday --> coffee_tuesday`, and the graph stays acyclic.

Other causal graphs add other kinds of edges. For example, in an [`ADMG`](@ref)
(acyclic directed mixed graph), `A <-> B` marks a hidden common cause of `A` and `B`. We'll meet those later; on this
page, a DAG is all we need.

Our world has four variables and five arrows. In CausalStructures we can write it down
almost exactly as we'd say it out loud:

```@example why
using CausalStructures

dag = DAG("sleep --> coffee + work, coffee --> work + mood, work --> mood")
```

The `+` is shorthand: `sleep --> coffee + work` means two arrows, one from `sleep` to
each of `coffee` and `work`. Let's look at it:

```@example why
using CairoMakie

pos = Dict(:sleep => (1, 1), :coffee => (0, 0), :work => (2, 0), :mood => (1, -1))
plot(dag; layout = pos, node_radius = 0.15)
```

Notice that the graph contains no numbers: it doesn't say that the effect of coffee is
`0.3`, or even that it is positive. It only records *which* variables cause which. This
turns out to be enough to decide what to adjust for.

## Letting the graph decide

Now we can ask the question we struggled with above: which variables should I adjust
for to estimate the effect of coffee on work?

```@example why
adjustment_set(dag, :coffee, :work)
```

Just `sleep`, which matches what we found by hand. And including `mood` is indeed a
mistake:

```@example why
is_valid_adjustment(dag, :coffee, :work, [:sleep, :mood])
```

We can also ask for *every* minimal set of variables that would work. Here there is only
one:

```@example why
all_adjustment_sets(dag, :coffee, :work)
```

Finally, we can ask for a formula that expresses the causal effect in terms of quantities
we can estimate from data:

```@example why
id(dag, :coffee, :work)
```

Don't worry too much about the notation yet. It reads: "to get the effect of coffee on
work, look at how work depends on coffee *within* each level of sleep,
then average over how common each level of sleep is". That's the same thing our
regression with `sleep_quality` did.

!!! note "The graph is an assumption"

    Everything on this page relies on the graph being right. If there were a fifth
    variable, say stress, that affected both coffee and work and we left it out
    of the graph, `adjustment_set` would happily give us an answer that is still
    confounded. A causal graph doesn't remove the need for domain knowledge; it is a
    precise way of writing that knowledge down and drawing its consequences.

    If you can't confidently draw every arrow, you are not stuck: other graph classes
    can express that uncertainty. See [Equivalence Classes](@ref equivalence-classes-guide).

## Where to go next

- [Getting Started](@ref) introduces d-separation, which explains *why* sleep must be
  adjusted for and mood must not.
- [Causal Identification](@ref causal-identification-guide) covers what to do when the
  confounder can't be measured, which is where front-door adjustment, instruments, and
  the `id` algorithm come in.

## [Further reading](@id further-reading)

If you want to learn causal inference itself, rather than this package, these are good
places to start:

- Pearl, Glymour & Jewell, *Causal Inference in Statistics: A Primer* (2016). A short
  and gentle introduction to causal graphs.
- Hernán & Robins, [*Causal Inference: What If*](https://miguelhernan.org/whatifbook)
  (2020). Free online, with an emphasis on epidemiology and applied work.
- [peters2017elements](@citet), *Elements of Causal Inference*. Free online, and more
  mathematical.
- [pearl2009causality](@citet), *Causality*. The standard reference.
