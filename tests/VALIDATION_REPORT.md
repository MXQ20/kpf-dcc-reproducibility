# Validation report

This report checks the released files and saved outputs. It does not rerun the long MATLAB controller experiments.

**Overall: PASS (86/86 checks passed)**

## Checks

| Status | Check | Detail |
|---|---|---|
| PASS | Required release files | missing=none |
| PASS | Published topology inventory | JSON files=30; expected=30 |
| PASS | Result JSON syntax | parsed=12; failures=0 |
| PASS | Release manifest hashes | verified=159; failures=0 |
| PASS | Frozen input hash: Step14_OD_demand_injection_and_routing_response.mat | C1236E0E0D39AF6B4D0C1454253B019C9BAFD6824F60EB799BBF81C30B56BA99 |
| PASS | Frozen input hash: Step18_five_signal_source_ablation_cascade.mat | F1ED961BBAE201E36C8577656DC08C9278486B746ABA07B34C20412255A1B2AA |
| PASS | Frozen input hash: Step19_multinode_trigger_postforcing_causal_test.mat | AEBBCE955273A27A80173C289B7F653C438906013BC1C11B9A2A7FB8315CF56F |
| PASS | Frozen input hash: henon_continuation_ensemble_holdout_synthetic_h01_h06.mat | 240D804CC0633879ABE90CA038146ED8A16F0C9C073B277ED34F08B0F758BE7B |
| PASS | Scenario and trajectory row counts | all 14 files match |
| PASS | Abilene replay anchors | rows=24; expected=24 |
| PASS | Geant replay anchors | rows=24; expected=24 |
| PASS | Held-out Uniform failed-node mean | observed=0.027619047619; expected=0.027619047619 |
| PASS | Held-out KPF-DCC failed-node mean | observed=0.00869047619048; expected=0.00869047619048 |
| PASS | Held-out Uniform service-loss mean | observed=0.0534131992526; expected=0.0534131992526 |
| PASS | Held-out KPF-DCC service-loss mean | observed=0.0175707455536; expected=0.0175707455536 |
| PASS | Held-out jointly non-worse scenarios | observed=82; expected=82 |
| PASS | Held-out exact ties | observed=40; expected=40 |
| PASS | No-KPF failed-node penalty (percentage points) | observed=2.05238095238; expected=2.05238095238 |
| PASS | No-KPF service-loss penalty (percentage points) | observed=3.84663207997; expected=3.84663207997 |
| PASS | Deferred-action failed-node penalty (percentage points) | observed=2.5619047619; expected=2.5619047619 |
| PASS | Deferred-action service-loss penalty (percentage points) | observed=4.85143998307; expected=4.85143998307 |
| PASS | Topology-transfer network count | observed=30; expected=30 |
| PASS | Topology Uniform failed-node mean | observed=0.060373244005; expected=0.060373244005 |
| PASS | Topology KPF-DCC failed-node mean | observed=0.0285355689457; expected=0.0285355689457 |
| PASS | Topology Uniform service-loss mean | observed=0.128677081425; expected=0.128677081425 |
| PASS | Topology KPF-DCC service-loss mean | observed=0.0606512656054; expected=0.0606512656054 |
| PASS | Topology either-endpoint adverse cases | observed=19; expected=19 |
| PASS | Topology jointly adverse cases | observed=16; expected=16 |
| PASS | Topology exact ties | observed=236; expected=236 |
| PASS | K7 holdout network count | observed=18; expected=18 |
| PASS | Single-field adverse cases in K7 holdout | observed=9; expected=9 |
| PASS | K7 adverse cases in synthetic holdout | observed=0; expected=0 |
| PASS | Single-field mean failed-node benefit (percentage points) | observed=7.00793650794; expected=7.00793650794 |
| PASS | K7 mean failed-node benefit (percentage points) | observed=5.74206349206; expected=5.74206349206 |
| PASS | Single-field mean service benefit (percentage points) | observed=12.5421756203; expected=12.5421756203 |
| PASS | K7 mean service benefit (percentage points) | observed=9.90941668213; expected=9.90941668213 |
| PASS | K7 scenarios with an action | observed=245; expected=245 |
| PASS | Static-OD Uniform failed-node mean | observed=0.125357142857; expected=0.125357142857 |
| PASS | Static-OD Uniform service-loss mean | observed=0.245670131077; expected=0.245670131077 |
| PASS | Static-OD Minimax failed-node mean | observed=0.0364285714286; expected=0.0364285714286 |
| PASS | Static-OD Minimax service-loss mean | observed=0.0924747585118; expected=0.0924747585118 |
| PASS | Static-OD CF-3 failed-node mean | observed=0.0328571428571; expected=0.0328571428571 |
| PASS | Static-OD CF-3 service-loss mean | observed=0.0779143694379; expected=0.0779143694379 |
| PASS | Static-OD KPF-DCC failed-node mean | observed=0.0320238095238; expected=0.0320238095238 |
| PASS | Static-OD KPF-DCC service-loss mean | observed=0.0810346600706; expected=0.0810346600706 |
| PASS | Static-OD KPF-DCC adverse cases | observed=3; expected=3 |
| PASS | Static-OD CF-3 adverse cases | observed=2; expected=2 |
| PASS | Released table rows: static_and_wf1_scenarios.csv | observed=84; expected=84 |
| PASS | Released table rows: wf3_cf3_scenarios.csv | observed=84; expected=84 |
| PASS | Released table rows: od3_scenarios.csv | observed=84; expected=84 |
| PASS | Released table rows: kpf_dev_reference.csv | observed=210; expected=210 |
| PASS | Held-out comparator roster | observed=10 methods; expected=10 |
| PASS | Held-out comparator present: Uniform foundation | present |
| PASS | Uniform foundation pooled failed-node fraction | observed=0.027619047619; expected=0.027619047619 |
| PASS | Uniform foundation pooled service loss | observed=0.0534131992526; expected=0.0534131992526 |
| PASS | Held-out comparator present: Minimax | present |
| PASS | Minimax pooled failed-node fraction | observed=0.00714285714286; expected=0.00714285714286 |
| PASS | Minimax pooled service loss | observed=0.0144338916811; expected=0.0144338916811 |
| PASS | Held-out comparator present: CF-3 | present |
| PASS | CF-3 pooled failed-node fraction | observed=0.00714285714286; expected=0.00714285714286 |
| PASS | CF-3 pooled service loss | observed=0.0144986407857; expected=0.0144986407857 |
| PASS | Held-out comparator present: Full KPF | present |
| PASS | Full KPF pooled failed-node fraction | observed=0.00869047619048; expected=0.00869047619048 |
| PASS | Full KPF pooled service loss | observed=0.0175707455536; expected=0.0175707455536 |
| PASS | Abilene replay window count | windows per sequence=12 |
| PASS | Abilene trajectory rows | observed=1728; expected=1728 |
| PASS | Abilene Standard KPF-DCC failed-node benefit | observed=0.0850694444444; expected=0.0850694444444 |
| PASS | Abilene Standard KPF-DCC service-loss benefit | observed=0.158020931057; expected=0.158020931057 |
| PASS | Abilene Standard KPF-DCC adverse sequences | observed=9; expected=9 |
| PASS | Abilene KPF-DCC with K7 failed-node benefit | observed=0.0364583333333; expected=0.0364583333333 |
| PASS | Abilene KPF-DCC with K7 service-loss benefit | observed=0.081956479447; expected=0.081956479447 |
| PASS | Abilene KPF-DCC with K7 adverse sequences | observed=3; expected=3 |
| PASS | GEANT replay window count | windows per sequence=4 |
| PASS | GEANT trajectory rows | observed=576; expected=576 |
| PASS | GEANT Standard KPF-DCC failed-node benefit | observed=0.0577651515152; expected=0.0577651515152 |
| PASS | GEANT Standard KPF-DCC service-loss benefit | observed=-0.0053034704971; expected=-0.0053034704971 |
| PASS | GEANT Standard KPF-DCC adverse sequences | observed=9; expected=9 |
| PASS | GEANT KPF-DCC with K7 failed-node benefit | observed=0.030303030303; expected=0.030303030303 |
| PASS | GEANT KPF-DCC with K7 service-loss benefit | observed=0.032958945126; expected=0.032958945126 |
| PASS | GEANT KPF-DCC with K7 adverse sequences | observed=3; expected=3 |
| PASS | Manuscript Abilene adverse-sequence counts | 9/48 to 3/48 |
| PASS | Manuscript GEANT adverse-sequence counts | 9/48 to 3/48 |
| PASS | Raw reversal contrast after independent strike (pp) | observed=6.27962962963; expected=6.27962962963 |
| PASS | Raw reversal contrast after cluster strike (pp) | observed=-6.28194444444; expected=-6.28194444444 |
| PASS | Remaining-route pressure Spearman rho | observed=0.322444970004; expected=0.322445 |
| PASS | Remaining-route pressure direction accuracy | observed=0.711093990755; expected=0.711094 |

## Current controller hashes

- `code\controller\henon_step24at_current_od_core.m`: `65C321103123918D93863CCDAA478E912EC0E6FF4EA277EC5113DA99E345A374`
- `code\controller\henon_step24at_ensemble_guard_core.m`: `D221FCF4F105ECFA757B4C90FDF76ADE9E96FE6DC688AE7F89A45E8D6BE0557F`
- `code\analysis\henon_step24at_sequence_core.m`: `8CD43C7838312D90A5C6CD14DFDCD561ABD1AEEBC07CB23D064055AAB8FEEA78`

The controller hashes are recorded rather than compared with historical development hashes because the public package may consolidate path handling and explicit experiment configuration without changing the frozen result files.
