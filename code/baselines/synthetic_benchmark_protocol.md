# Hénon strong-baseline benchmark v1

This protocol is frozen before the strict current-OD CAL outcomes are opened.
It defines eight comparators against the full KPF controller and cannot be
changed in response to CAL or BLIND efficacy.

## Shared experimental conditions

- Same 100-node ER, WS and BA scenario identities as full KPF.
- Same two first-strike states, seven continuation forcing families and
  selected snapshot position 66.
- Same 0.25 uniform-capacity foundation.
- Same maximum action budget:
  `0.5 * median(nonzero intact baseline node load)`.
- Same unweighted shortest-path cascade simulator, fixed observed OD field,
  terminal failed-node fraction and terminal service loss.
- A budget is a maximum, not a requirement; abstention or partial use is
  permitted where the algorithm specifies it.
- No comparator may observe an unobserved future forcing branch.

## Prespecified comparators

1. **Uniform+**: allocate the full budget uniformly across all nodes before
   the first strike.
2. **Degree**: allocate the full budget in proportion to intact node degree
   before the first strike.
3. **Load**: allocate the full budget in proportion to intact baseline transit
   load before the first strike.
4. **Minimax**: allocate the full budget by observable water filling against
   neutral and currently observed trigger loads before the first strike.
5. **WF-1**: after the first committed post-strike overload wave, perform at
   most one capacity water-filling action using only the current load.
6. **WF-3**: after committed post-strike overload waves, perform at most three
   capacity water-filling actions, each using one third of the maximum budget
   and only the then-current load.
7. **CF-3**: a simplified capacity-only counterfactual controller without
   K/P/F. At the initial decision it evaluates allocation templates under the
   observed trigger OD; after each committed wave it evaluates them under the
   currently observed OD. It uses the same maximum of three actions and safe
   lexicographic terminal selection.
8. **OD-3**: after committed overload waves, perform at most three
   demand-conserving OD redistributions selected by current-load exposure and
   current-OD counterfactual rollout.

The **Full KPF** result is read directly from the frozen strict current-OD
controller output; it is never reconstructed inside the baseline scripts.
The 0.25 foundation without any additional action is retained as an analysis
reference but is not counted among the eight strong comparators.

## Execution order

The migrated implementation is first regression-tested on CAL R07--R08.
After software, budget, conservation and scenario-identity gates pass, the
identical hashed implementation is applied to BLIND R11--R12. Scientific
performance cannot authorize code changes or reruns.

## Frozen algorithm lineage

The static, WF-1, WF-3, CF-3 and OD-3 algorithm bodies are mechanically
migrated from the archived Step24AV, Step24BI and Step24BL implementations.
Changes are limited to strict-Hénon input adapters, current full-KPF result
columns, audit output and evidence-role labels.

