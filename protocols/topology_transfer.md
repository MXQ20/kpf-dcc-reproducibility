# Prospective geographic-topology transfer, version 1

Frozen on 2026-09-23, before any KPF/Uniform outcome was computed for this
30-network set. This is a new, separate experiment; none of the previous
five-network external-transfer outcomes are pooled into it. The definitive
ordered input list and SHA-256 digests are in `NETWORKS.csv`.

## Question and evidence boundary

Does the already frozen Hénon/KPF controller retain its advantage over the
matched uniform-capacity foundation on a geographically broader set of
published communication-network topologies? Every selected network is run and
reported, including adverse and exact-tie cases. No network may be replaced
after outcomes are observed. These are public geographic topology *subgraphs*
as distributed by TopoHub; coordinates display nodes, and edges record
adjacency. They are not measured cable trajectories, physical-distance routes,
or a test with observed traffic. The model continues to use unweighted hop
routing and the existing equal-shortest-path convention. Source repository:
`https://github.com/piotrjurkiewicz/topohub`, commit
`db1a31247ffd4ed5875d584c91fed305a3f94a1e` (2025-09-30 release).

## Input-only sampling, fixed before outcomes

The Topology Zoo snapshot has 203 JSON networks. Structural eligibility:
undirected non-multigraph, connected, 10–60 nodes, valid finite latitude and
longitude for every retained node, valid edge references, and no overlap with
the earlier five development or five new-network transfer inputs. The 169
eligible JSONs were stratified by the predominant geographic continent of
their retained nodes (at least 80%); one time-stamped series contributes at
most its latest version. The selected coverage quotas are Africa 2, South
America 1, Oceania 3, Asia 6, Europe 9, North America 9. Within a stratum,
networks span the size range rather than selecting by KPF performance. The
selection is a geography/size-diverse stress-test sample, not a probability
sample or a claim to represent every operator or country. `NETWORKS.csv`, not
any future aesthetic change to the map, is the immutable evaluation set.

The earlier synthetic-network 84 scenarios, earlier five external networks,
and this new 30-network set are three distinct evidence sets. If an input name
is discovered to have been used previously in another result, disclose this
and do not describe that network as blind. An input/software problem permits
documented repair and a complete rerun of the affected protocol, not silent
substitution. Scientific underperformance never permits exclusion.

## Demand, controller, and comparison

Topology Zoo JSON `graph.demands` is empty in this set. Its `graph.stats.demands`
field is derived metadata, **not a measured OD matrix**. Consequently the
single frozen OD rule is TopoHub's `uni` convention: for every unordered pair
`i<j`, baseline demand = 1, with a symmetric zero-diagonal OD matrix. This is
called **uniform all-pairs synthetic OD** throughout; it must not be called
native, measured, or real traffic. Each forcing perturbs the node multipliers
on that same OD and then renormalizes total demand to its baseline total.

Use the shared current-OD controller with topology-level pre-initial deferral
disabled (`topologyPreinitialGate = false`), together with the frozen source
templates, Hénon settings, deterministic target-group mapping and
routing/cascade utility. Do not retune. Baseline network capacity is 1.20
times baseline route load, while matched Uniform and Full KPF both start with
1.25 times the same load. The controller's capacity group budget remains 0.50
times the median positive baseline load, with the original per-node count cap,
snapshot 66, preinitial budgets, and candidate sequence [4,1,6]. Geographical
distances and coordinates are never used in routing or policy state.

For each network, apply independent-chaos or cluster-Laplacian-chaos first
strike, then all seven frozen continuations: neutral all-pairs OD,
independent, cluster-Laplacian, mixed independent-cluster,
centrality-localized, temporal-burst, and signed-dual-lobe. This is
`30 networks × 2 first strikes × 7 continuations = 420` paired scenarios.
No result from a pilot may be used to alter this grid. Numerical and safety
gates must pass before any performance conclusion is accepted.

## Reporting and figure semantics

Primary descriptive outcomes are the paired terminal failed-node fraction and
OD service-loss fraction. For each outcome report the pooled ratio of means
`(mean(Uniform) - mean(KPF)) / mean(Uniform)`; also give network-level means,
all 420 scenario rows, both absolute differences in percentage points
`100 × (Uniform - KPF)`, exact ties, jointly non-worse count, and every
adverse case. If the denominator is zero, the relative ratio is undefined,
not zero. Do not infer a confidence interval from 420 correlated scenarios as
if they were independent networks. Any inferential resampling must be by
network and explicitly separated from the descriptive results.

The geographical atlas may show only the frozen node/edge/coordinate data.
No map position, marker, or color can encode nonexistent/unfinished KPF
outcomes. A results panel is released only after complete 30/30 software
checks and the exact 420-row aggregate pass. Figure labels use Times New
Roman, white background, light coastline, low-saturation colors, and the same
positive direction `Uniform − Full KPF` as the preceding results figure.
