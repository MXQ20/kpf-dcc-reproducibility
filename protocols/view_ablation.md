# True end-to-end KPF component ablation specification

## Status of the stopped run

`current-od-ablation-dev-20260906-a` is a risk-gate projection diagnostic,
not a component ablation. Its masks affect the supra-Laplacian state, the
KPF risk gate and the risk tie-break, but K-, P- and F-derived features still
instantiate the candidate actions. It must not be resumed or reported as
`no-KPF`, `K-only`, and so on.

## Scientific question

The valid experiment asks whether each observed view contributes to the
complete decision pipeline when terminal counterfactual rollout, the outer
action-template family, budgets and cascade model are held fixed.

## Fixed quantities

- Hénon inputs, snapshots, source-to-target mapping and OD normalization
- DEV realizations R02--R06 and all 210 scenario definitions
- `policyType == 18`
- pre-initial and post-wave decision opportunities
- four pre-initial budget fractions and 262 post-wave action templates
- total capacity/OD budget and per-template budget split
- deterministic terminal cascade simulator
- terminal failure and service-loss safety guards
- lexicographic terminal-loss selection and abstention
- routing, capacity, cascade and evaluation rules
- strict current-OD-only information set
- topology-level pre-initial deferral enabled
  (`topologyPreinitialGate = true`)

Only the availability of K, P and F observations may vary.

## View ownership

### K: threshold frontier

- `AtRiskMask`, `TimeToThreshold`, `Velocity`
- densest hazard-clock window and synchrony `Q`
- urgency, projected urgency and time-weighted danger-front scores
- K-layer graph, K state and K--P/K--F couplings

### P: physical network state

- current/reference load and load-to-capacity stress
- active physical adjacency, shortest-route incidence and route stress
- route centrality, rerouting-transfer exposure and graph locality
- topology-coherence/random-like diagnostic
- P-layer graph, P state and K--P/P--F couplings

### F: functional service state

- current OD magnitudes used as service priority
- node service pressure and service-route exposure
- functional bundle retention and physical--functional dependence
- F-layer graph, F state and K--F/P--F couplings

Inputs needed only to enforce feasibility (active nodes, extant routed pairs,
non-negative demand and total-demand conservation) are not decision features.

## Mask propagation

Each mask must act at all four decision stages:

1. state construction;
2. pre-initial and post-wave candidate instantiation;
3. KPF-derived risk safety gate;
4. KPF-derived risk tie-break.

The full `[1 1 1]` branch must execute the existing frozen code path exactly,
with bitwise-equal result and audit structures. Reduced masks must use a new
explicitly projected candidate-instantiation path.

## Projected candidate instantiation

All component scores are normalized separately before combination. Missing
components contribute zero and must not be evaluated merely to be discarded.

- Capacity-node score: normalized sum/product of available K urgency, P
  stress/reference/route exposure and F service pressure. Interactions exist
  only when all participating views are enabled.
- OD-pair score: K--P danger-transfer exposure only when K and P are enabled;
  P route-stress/centrality terms only when P is enabled; F pair-demand and
  service-route terms only when F is enabled.
- Synchrony-adaptive budget timing is enabled only when K is enabled;
  otherwise the fixed locked per-slot budget is used.
- Topology-coherence filtering and graph-distance localization are enabled
  only when P is enabled.
- Service-weighted capacity modes are enabled only when F is enabled.

For `[0 0 0]`, action templates are instantiated using deterministic neutral
rotations of active node IDs and feasible routed-pair IDs. They may inspect
active/feasible sets and enforce conservation, but may not rank nodes or pairs
using threshold, load, topology, route, OD-priority or service-dependence
features. Terminal rollout remains available because it is the controlled
factor held constant across all eight variants.

The number and nominal budget structure of the outer templates remain fixed.
Duplicate reduced-view proposals are retained or deterministically de-duplicated
under one rule fixed before DEV execution; the rule and resulting feasible
candidate count must be reported.

## Eight variants

| Label | Mask | Permitted decision observations |
|---|---:|---|
| no-KPF | 000 | feasibility only |
| K | 100 | K |
| P | 010 | P |
| F | 001 | F |
| KP | 110 | K and P |
| KF | 101 | K and F |
| PF | 011 | P and F |
| full KPF | 111 | K, P and F |

## Mandatory software gates before a DEV run

1. Full-regression gate: `[1 1 1]` is bitwise equal to the frozen strict
   current-OD-only controller for result and audit structures.
2. Unobserved-branch gate: replacing all six unrealized OD branches leaves
   every current/current output unchanged.
3. Disabled-view access gate: instrumentation records zero decision-feature
   reads from each disabled view in candidate instantiation, risk gating and
   tie-breaking.
4. Candidate-bank reproducibility gate: repeated instantiation produces the
   same candidate matrices, budgets, feasibility flags and hashes.
5. no-KPF neutrality gate: permutations of K/P/F feature arrays, while
   leaving cascade feasibility inputs fixed, do not change the neutral
   candidate bank or selected action.
6. Conservation gates: capacity budget, OD symmetry, zero diagonal,
   non-negativity and total demand remain within frozen tolerances.
7. Same-simulator gate: every variant calls the identical deterministic
   terminal cascade certificate.

Only after all seven gates pass may R02--R06 be executed. CAL and BLIND remain
closed. No internal K/P/F adjustment is permitted until this diagnostic is
complete and interpreted.

## Interpretation

The stopped risk-gate projection answers only whether the final KPF graph-risk
screen changes decisions after KPF-informed proposals already exist. The true
end-to-end ablation answers whether K, P and F observations improve the entire
proposal-and-selection pipeline over a neutral proposal generator under the
same terminal rollout and action budget.
