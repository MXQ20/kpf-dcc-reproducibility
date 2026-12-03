# Hénon KPF structural-rule ablation, DEV v1

Recorded before execution on 2026-09-09. The user requested C-panel structural
ablations corresponding to controller A, with an inset of pooled outcomes.
This is a mechanism experiment on already-developed scenarios, not a new
blind test. All variants and all adverse results will be retained.

## Hypothesis and fixed factors

Assess whether controller entry, ranking, post-wave action families and
terminal safety screening contribute to the frozen full KPF pipeline.
No positive penalty or target improvement is required for a valid result.

The full reference is `henon_step24at_current_od_v1/current-current-dev-20260905-b`.
Its scientific K/P/F roles, source inputs, OD mapping, candidate construction,
routing, capacity, cascade, total budget, maximum slots, risk definitions,
terminal simulator and evaluation rules remain frozen except the explicitly
named switch. This experiment uses all K/P/F views, and strictly current-only
post-wave functional and proposal information. Pre-initial decisions use the
neutral and observed trigger fields as in the frozen reference.

DEV R02–R06 × ER/WS/BA × two first strikes × seven continuation fields,
snapshot position 66: 210 matched scenarios per variant. The six new variants
require 1,260 simulations. Full reference data are reused after exact
result/audit regression against the frozen core, with archival CSV checks.
No CAL or BLIND simulations are included or used to tune these variants.

## Single-rule treatments

| ID | Label | The only treatment |
|---:|---|---|
| 0 | Full | All original rules. Regression reference. |
| 1 | NoTopologyGate | Disable both random-like pre-initial deferral and the inner spatial-view-1 topology filter. |
| 2 | AlwaysDeferred | Skip pre-initial selection; retain budget and all decision slots for the unchanged post-wave controller. |
| 3 | NoEquivalenceBand | Replace the pre-initial 1/N service/failure equivalence width by zero, keeping numerical tolerance, minimum-budget preference and final tie-breaking. |
| 4 | CapacityOnly | Remove all hybrid post-wave candidates; retain all 52 original pure-capacity candidates. |
| 5 | HybridOnly | Remove pure-capacity post-wave candidates; retain all 210 original capacity–OD candidates with their original capacity component. |
| 6 | NoTerminalGuard | Remove only post-wave failure/service non-worsening admission constraints; retain P/F/J screening, endpoint simulation, endpoint ranking and the original pre-initial guard. |

The original candidate IDs and per-template budget splits are retained.
Pure-capacity IDs: 1:8, 11:14, 23:42, 243:262. Hybrid IDs: 9:10, 15:22,
43:242. The historical MMTM Step24AY CapacityOnly filter accidentally omitted
23:42; that defect is not reproduced. This is a new, explicitly defined
Hénon family ablation, not reuse of the historical result.

Removing terminal admission checks may yield terminal-worsening candidates
or actions. These are measured treatment outcomes for variant 6, not software
failures by definition. Violations of gates that remain enabled, graph
validity, budgets, demand conservation or the declared family filter do fail
the run. No additional hidden guard is added to force desirable outcomes.

## Checks and checkpoints

1. Verify hashes of frozen source inputs, full core and scenario references.
2. MATLAB code checking plus smoke fixtures R02 ER (trigger1,forcing3),
   WS (trigger1,forcing3), BA (trigger1,forcing1), chosen for route and
   pre/post-stage coverage rather than favorable treatment results.
3. For variant 0 require exact `isequaln` result and audit versus the frozen
   current-OD core with all views and both current-only flags enabled.
4. Compare the smoke full outcomes, actions, budget and candidate IDs with
   archived full DEV results; check unchanged baseline reconstruction.
5. For every variant perturb unrealized continuation fields in the WS
   fixture, leaving the observed field and supplied neutral/trigger inputs
   unchanged; require unchanged results/audits.
6. Inspect declared filter/gate counters, candidate reproducibility,
   conservation, finiteness and active safety checks for every scenario.
7. Save each completed scenario, then write per-realization results and
   completion summaries. Resume only checkpoints with the same core hash
   and experiment inputs. Software failures stop the queue.

## Reporting and planned figures

Report pooled failed-node fraction, service loss, actions, used budget,
pre-initial actions, abstentions, evaluated candidates, active-gate violations
and descriptive terminal-worsening counts. Summaries use exact paired
ScenarioKey alignment with Full.

C main graph: loss of relative improvement compared with full KPF, expressed
in percentage points relative to the common uniform foundation, separately
for failure and service. C inset: pooled ABSOLUTE failed-node fraction against
service loss for full and six treatments; preserve exact coordinates and
label overlaps. Zero or negative ablation penalties remain visible.

Below the profile, optionally show each treatment's Better/Same/Worse/Mixed
composition versus Full, with an explicit direction and 1e-12 comparison
tolerance. Mixed means one endpoint improves and the other worsens.

If uncertainty is added, resample matched realization–topology clusters
(15 clusters, each 14 scenarios) 20,000 times using a separately recorded
analysis seed; use paired percentile 95% intervals and exact sign-flip tests
on cluster differences. DEV inference is descriptive mechanism evidence;
it is not confirmatory blind support. Do not treat 210 scenarios as 210
independent network realizations.

## Compute and scheduling

Machine observed: Intel i7-14700HX, 20 physical / 28 logical cores, 16 GB RAM.
About 2.2 GB RAM was free during setup. One MATLAB worker runs at a time to
avoid memory contention; scenario checkpoints permit pause/resume. Runtime
will be estimated from the completed smoke and first realization, not from
an arbitrary wall-clock promise. No unrelated process is terminated.

## Figure-A consistency

Pre-initial candidate bank = 4 budget fractions × 5 spatial templates = 20.
Post-wave bank = 22 initial templates + 12 × 20 = 262. Three total decision
slots include an executed pre-initial intervention; after it executes at most
two post-wave decisions remain. The loose 806 candidate-slot bound is not
an observed rollout/evaluation count and excludes references/audit repeats.

The frozen synthetic controller includes topology-level pre-initial deferral.
The full reference therefore uses `topologyPreinitialGate = true`; only the
declared `NoTopologyGate` treatment disables it.
