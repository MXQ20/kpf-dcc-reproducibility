# Measurement-derived OD baseline benchmark

## Purpose

This experiment tests whether the controller comparison survives when the
unit all-pairs demand foundation is replaced by measurement-derived static OD
structure.  It is a retrospective simulator replay on Abilene and Germany50,
not a time-resolved traffic experiment or a field-deployment validation.

## Frozen scenario set

- Networks: Abilene and Germany50 from the existing SNDlib bundle.
- Demand preprocessing: opposite directed demands are aggregated, positive
  unordered-pair demands are normalized by their mean, and zero-demand pairs
  are retained, exactly as in the existing empirical KPF replay.
- Scenario construction: snapshot position 66, two observed first-strike
  fields and seven continuation families, giving 28 matched scenarios.
- Cascade model: unweighted shortest-path routing, synchronous overload
  removal, 0.25 capacity foundation, fixed OD within each branch, and the
  existing terminal failed-node and service-loss endpoints.
- Maximum intervention budget: 0.5 times the median positive intact baseline
  node load for each network.

## Frozen controller roster

1. Uniform foundation with no additional action.
2. Degree-centrality allocation using the full budget before first trips.
3. Baseline-load allocation using the full budget before first trips.
4. Minimax allocation against the neutral and currently observed first-strike
   loads using the full budget before first trips.
5. CF-3, a view-free three-decision counterfactual controller.  It screens
   capacity templates under the currently observed OD field and never observes
   the later continuation before the pre-initial decision.
6. KPF-DCC, read from the archived corrected empirical replay rather than
   reconstructed in the benchmark script.

These arms share the topology, capacity foundation, scenario, cascade model,
terminal endpoints and maximum numerical budget.  Their action support,
decision timing, realized expenditure and opportunity to abstain differ, so
the comparison is controlled but not an identical intervention protocol.

## Reporting rules

- Report every frozen arm, including an arm that outperforms KPF-DCC.
- Report pooled failed-node fraction, pooled service loss, mean realized
  budget, action count and either-endpoint adverse count relative to Uniform.
- Treat all comparisons as descriptive because there are only two networks
  and both informed earlier interface correction.
- Do not describe Degree, Load, Minimax or CF-3 as externally established
  state-of-the-art implementations.  They represent widely used centrality,
  load-prioritization, robust-allocation and simulation-based receding-horizon
  control principles under this paper's model.

