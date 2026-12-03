# Hénon strict current-OD blind protocol v1

## Evidence role

R11 and R12 are newly generated, never-opened BLIND realizations. R02--R06
remain DEV, R07--R08 remain CAL, and the previously opened R09--R10 are not
eligible for blind claims.

## Frozen scientific specification

- Topologies: ER, WS and BA, 100 nodes each.
- Network seeds: `20260802 + (topologyIndex-1)*10000 + realization-1`.
- Mapping seeds: `20261700 + (topologyIndex-1)*10000 + realization-1`.
- ER target mean degree: 6.
- WS neighbour count and rewiring probability: 6 and 0.10.
- BA edges per new node and initial clique size: 3 and 4.
- High-response mapping: response dimension 10, five random candidates,
  500 random diagnostic partitions, 500 projection directions and 50,000
  balanced-swap proposals.
- Selected snapshot position: 66.
- First strikes: independent chaos and cluster-Laplacian chaos.
- Continuations: the same seven frozen forcing families used in DEV/CAL.
- Foundation capacity margin: 0.25; no-defense margin: 0.20.
- Total intervention budget: `0.5 * median(nonzero baseline node load)`.
- Controller: full KPF policy 18 with strict current-OD information only.
- Controller configuration: topology-level pre-initial deferral enabled
  (`topologyPreinitialGate = true`).
- No Hénon parameter, KPF state definition, view weight, candidate family,
  action template, budget, cascade rule, metric or data role may be altered.

## Blindness and lineage gate

The generator must exactly reproduce both adjacency and high-response mapping
for R01 and R10 in every topology before it is allowed to create R11--R12.
The resulting R11--R12 input MAT file is hashed and made read-only before any
controller execution. Controller outcomes cannot trigger regeneration,
retuning or rerunning. A rerun is permitted only for a documented software,
lineage, safety, budget or OD-conservation failure, and the failed attempt must
be retained.

## Primary evaluation rule

The two BLIND realizations are reported in full. Relative to the matched
uniform-capacity foundation, pooled final node failure and pooled final service
loss are the two co-primary outcomes. Every individually worsened scenario is
reported regardless of the pooled result. Software and audit validity are
separate from scientific success.

