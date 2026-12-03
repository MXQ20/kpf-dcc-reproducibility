# Multi-window measured-OD replay audit

Paired day-block bootstrap: 10,000 replicates; seed 20261126.
All benefits are relative to the matched Uniform arm at the 60-minute endpoint.

## Abilene

- Sequence design: 48 paired sequences; 12 future measured-OD windows per sequence.
- Standard KPF-DCC: final failure benefit 8.507 pp (95% CI 5.556 to 11.285); final service benefit 15.802 pp (95% CI 8.441 to 22.945); trajectory-mean benefit 10.214/19.863 pp; adverse 9/48 (joint 4/48); worst harm 41.667/60.872 pp; CVaR95 22.222/39.351 pp.
- KPF-DCC with K7: final failure benefit 3.646 pp (95% CI 1.736 to 5.382); final service benefit 8.196 pp (95% CI 3.813 to 12.506); trajectory-mean benefit 4.297/9.315 pp; adverse 3/48 (joint 2/48); worst harm 41.667/60.872 pp; CVaR95 16.667/28.043 pp.
- Trajectory audit: 0 failure-monotonicity violations and 0 timestamp-order violations.

## GEANT

- Sequence design: 48 paired sequences; 4 future measured-OD windows per sequence.
- Standard KPF-DCC: final failure benefit 5.777 pp (95% CI 1.799 to 9.186); final service benefit -0.530 pp (95% CI -9.159 to 6.284); trajectory-mean benefit 8.310/2.667 pp; adverse 9/48 (joint 5/48); worst harm 27.273/77.697 pp; CVaR95 22.727/73.912 pp.
- KPF-DCC with K7: final failure benefit 3.030 pp (95% CI 1.610 to 4.545); final service benefit 3.296 pp (95% CI 1.141 to 5.795); trajectory-mean benefit 3.693/3.909 pp; adverse 3/48 (joint 1/48); worst harm 9.091/7.632 pp; CVaR95 3.030/3.231 pp.
- Trajectory audit: 0 failure-monotonicity violations and 0 timestamp-order violations.

