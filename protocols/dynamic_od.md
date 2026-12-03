# Frozen multi-window measured-OD replay

Frozen before endpoint computation on 26 November 2026.

## Question

Does an intervention selected from the current measured OD matrix retain a
benefit when the same network is exposed to every subsequent measured OD
snapshot over the next hour, with damage and capacity changes inherited from
one traffic window to the next?

## Data and chronology

- Abilene uses its native five-minute OD matrices; each replay contains the
  12 consecutive future matrices from `t+5` through `t+60` minutes.
- GEANT uses its native fifteen-minute OD matrices; each replay contains the
  four consecutive future matrices from `t+15` through `t+60` minutes.
- Twenty-four deterministic, archive-wide anchors are used per network. An
  anchor is eligible only if the complete next-hour sequence exists and all
  timestamps pass the existing data-quality exclusions.
- At time `t`, the measured OD matrix defines the capacity foundation and is
  perturbed by one of the same two frozen first-strike fields used in the
  one-transition experiment.
- The controller completes its existing first-strike/first-continuation
  logic at the first future snapshot. Thereafter, every measured snapshot is
  applied in chronological order and its deterministic overload cascade is
  allowed to terminate before the next snapshot arrives.
- Failed nodes and capacity changes persist across traffic windows. The next
  measured snapshot replaces any transient OD redistribution from the prior
  window. No additional controller action is introduced after the first
  future snapshot.
- Every measured matrix is rescaled to the same positive total OD within a
  replay. The experiment isolates temporal spatial redistribution rather than
  total-volume growth.

The overload-round index is not equated with wall-clock time. Instead, OD
changes occur only at their measured five- or fifteen-minute boundaries, and
the cascade is resolved within each traffic window.

## Arms and pairing

1. Uniform 0.25 capacity foundation with no additional action.
2. Frozen standard KPF-DCC.
3. Frozen KPF-DCC with the existing K7 pre-initial screen.

All three arms receive exactly the same anchor, first-strike field and ordered
measured-OD sequence. K7 does not observe any future measured matrix.

## Sample size

For each network: 24 anchors x 2 first-strike fields = 48 paired sequences.
Across Abilene and GEANT: 96 paired sequences and 288 arm trajectories.

## Outcomes

The co-primary endpoints are final failed-node fraction and final service loss
at 60 minutes. Secondary outcomes include either-endpoint and joint adverse
rates relative to Uniform, worst harm, CVaR95, the area under the window-wise
failure and service-loss trajectories, action rate, budget, abstention and
controller runtime. Every adverse sequence is retained.

Uncertainty intervals use paired resampling of whole observed days within each
network. Results are reported separately for Abilene and GEANT before any
pooled descriptive summary.

## Interpretation rule

The experiment supports multi-window measured-traffic transfer only when the
mean paired benefits for both final endpoints are non-negative and their
paired day-block intervals are reported. K7 is described as reducing temporal
mismatch risk only if it improves adverse frequency or tail harm while
retaining positive mean benefit and nontrivial action. No result is described
as live deployment, continuous-time control or universal protection.
