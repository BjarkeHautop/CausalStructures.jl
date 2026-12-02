# [PAG Causal Effects](@id pag-causal-effects-guide)

Suppose you have run a causal discovery algorithm that allows for hidden confounders.
What comes back is not a single graph but a [`PAG`](@ref): a summary of every
[`MAG`](@ref) that fits the data equally well, with circle marks wherever the data
couldn't decide. Can you still estimate causal effects?

Sometimes yes, sometimes only partially, and sometimes not at all. This guide shows how
to tell which case you're in. It builds on [Equivalence Classes](@ref
equivalence-classes-guide) and [Causal Identification](@ref
causal-identification-guide).

```@example pc
using CausalStructures
using CairoMakie
using NetworkLayout
```

## Adjustment with a PAG

Consider the MAG from [Equivalence Classes](@ref equivalence-classes-guide), where
`A` and `B` share a hidden common cause, and `C` and `B` each cause their successor,
with an added direct effect `A --> D`:

```@example pc
mag = MAG("A <-> B, C --> B --> D, A --> D")
pag = mag_to_pag(mag)
plot(pag)
```

The resulting PAG contains the circle-marked edge `A o-> B`. Depending on which MAG
in the equivalence class is the true graph, this edge can correspond to either
`A --> B` or `A <-> B`.

Consequently, [`backdoor_set`](@ref) cannot determine an adjustment set from the
PAG alone:

```@example pc
backdoor_set(pag, :A, :D) === nothing
```

In particular, whether `B` needs to be included in an adjustment set depends on how
the circle at `A` is resolved.

Not every effect here is uncertain. For the effect of `B` on `D`, the PAG admits
an adjustment set that is valid for every MAG in the equivalence class. The
generalized adjustment criterion (GAC) can therefore be applied directly to the
PAG with [`all_adjustment_sets`](@ref):

```@example pc
all_adjustment_sets(pag, :B, :D; minimal=false)
```

## When the answer depends on the MAG

For the effect of `A` on `D`, no single adjustment set works for every MAG. But we can
still ask: for each MAG the true graph *could* be, which adjustment set would be valid?
[`pagcauses`](@ref) considers MAGs compatible with the PAG and returns adjustment sets that are valid in at least one such MAG [wang2025pagcauses](@cite):

```@example pc
pagcauses(pag, :A, :D)
```

For this example, the empty set is valid when `A --> B`, since there is then no
backdoor path from `A` to `D` through `B`. When `A <-> B`, `B` must instead be
included to block the path through the hidden common cause. Thus `{B}` is a valid adjustment set in that case; nonminimal supersets such as `{B, C}` may also be returned when they are valid.

So the PAG doesn't tell us *the* answer, but it narrows it down to a short list. If you
estimate the effect once for each set, the true effect is among your estimates (up to
estimation error). If they all roughly agree, the uncertainty in the graph doesn't
matter for your question.

Similarly for the effect of `C` on `D`:

```@example pc
pagcauses(pag, :C, :D)
```

The empty set is valid when `C --> B`. When `C <-> B`, `C` is not an ancestor of
`D`, so there is no effect to adjust for.

If there is no MAG compatible with the PAG in which `D` can have a causal effect on
`A`, `pagcauses` returns no possible causal effect:

```@example pc
pagcauses(pag, :D, :A)
```

This is consistent with [`possible_ancestors`](@ref).

!!! note "No selection bias"

    [`pagcauses`](@ref), [`possible_local_structures`](@ref), and
    [`maximal_local_mag`](@ref) assume that the PAG has no selection bias, matching
    the assumptions in the source papers. Selection bias shows up as an
    undirected edge in a PAG, and all three functions throw an `ArgumentError`
    if the PAG has one:

    ```@repl pc
    selection_pag = PAG("A --- B --- C --- D --- A")
    pagcauses(selection_pag, :A, :B)
    ```

!!! note "Why not just enumerate the MAGs?"

    One could enumerate all MAGs with [`enumerate_mags`](@ref) and apply
    [`backdoor_set`](@ref) to each one. However, the number of MAGs in a Markov equivalence class grows as ``O(3^{(d^2-d)/2})`` with the number of nodes `d`.

    `pagcauses` avoids constructing these MAGs. Instead, it uses graphical conditions
    to check whether a candidate adjustment set can be valid for a MAG compatible
    with the PAG. This reduces the complexity to ``O(5^d d^6)``
    ([wang2025pagcauses](@citet), Section 3.4).

    Depending on your graph size, the brute force approach could of course still be faster in practice.

## Local structures

`pagcauses` builds on a smaller graphical primitive:
[`possible_local_structures`](@ref). For a single node `x`, this function enumerates
which subsets of its circle-marked neighbors could resolve to `x <-> v`, with the
remaining circle-marked edges resolving to `x --> v`, in some consistent MAG
[wang2023localbk](@cite):

```@example pc
possible_local_structures(pag, :A)
```

`A` has one circle-marked neighbor, `B`, so there are two local structures: the
empty set, corresponding to `A --> B`, and `{B}`, corresponding to `A <-> B`.
Pairing a local structure with [`maximal_local_mag`](@ref) resolves the edges around
`A` implied by this local background knowledge:

```@example pc
plot(maximal_local_mag(pag, :A, Symbol[]))
```

```@example pc
plot(maximal_local_mag(pag, :A, :B))
```

These correspond to the two cases considered by `pagcauses(pag, :A, :D)`: the first
gives `{}` as a valid adjustment set for `A` and `D`, while the second gives `{B}`.
The result is returned as [`UNKNOWN`](@ref) rather than `MAG`, since local
background knowledge about one node need not resolve every circle in the graph.

## General identification

The methods above are each sufficient, not necessary: an effect can be identifiable
even when no adjustment set exists. [`idp`](@ref) and [`cidp`](@ref) implement the
IDP/CIDP algorithms of [jaber2022causal](@citet), the PAG analogues of [`id`](@ref)
and [`idc`](@ref) (see [General identification](@ref
general-identification)): they decide identifiability of `P(y | do(x))` and
`P(y | do(x), z)` from a PAG and, when identifiable, return the estimand.

Consider a MAG where `A` confounds `X`, `B --> X`, and `X` causes `Y`, and view the Markov equivalence class:

```@example pc
mag3 = MAG("B --> X, A <-> X, A --> Y, X --> Y")
pag3 = mag_to_pag(mag3)
plot(pag3)
```

We can then check whether the effect of `X` on `Y` is identifiable with
[`idp`](@ref):

```@example pc
idp(pag3, :X, :Y)
```

The effect is identifiable (through the witnessed backdoor structure), and
conditioning on the confounder `A` also identifies the conditional effect:

```@example pc
cidp(pag3, :X, :Y; given = :A)
```
