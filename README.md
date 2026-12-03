# KPF-DCC reproducibility files

This repository contains the code, fixed inputs and scenario-level results used in *Damage-conditioned counterfactual control of communication-network cascades*. It covers the damage-conditioned reversal, KPF-DCC evaluation and ablations, transfer across 30 published topologies, the seven-field K7 screen, static-OD comparisons, and chronological Abilene and GEANT traffic replays.

## Contents

- `code/source`: source-field generation and OD mapping
- `code/cascade`: cascade and mechanism experiments
- `code/controller`: KPF-DCC and K7 controller code
- `code/baselines`: comparator implementations and static-OD benchmark
- `code/analysis`: statistical analyses, audits and measured-OD replay
- `data/inputs`: fixed synthetic, topology and controller inputs
- `data/anchors`: timestamps used in the measured-OD replay
- `protocols`: frozen or prespecified experiment descriptions
- `results`: scenario-level outputs and summary files reported in the paper
- `tests`: short checks for the released files

The original development workspace contained intermediate runs and repeated copies of large input files. They are not included here. The released results are organized by manuscript experiment rather than by development date.

`CODE_MANIFEST.csv` records the size and SHA-256 digest of every released
file except the manifest itself and generated validation reports.

## Software

The MATLAB analyses were run with MATLAB R2025a on Windows 11. The Python analysis for the measured-OD replay uses Python 3.11 and NumPy; the tested version is listed in `requirements.txt`.

See `ENVIRONMENT.md` for the tested runtime and commands.

Most MATLAB functions are self-contained. Some plotting or optional analysis functions may require a MATLAB toolbox. The smoke test checks the files needed for the released numerical results without rebuilding every figure.

## First check

Open MATLAB in the repository root and run:

```matlab
RUN_SMOKE_TEST
```

This checks the released inputs, controller utilities and representative outputs. It does not rerun the full controller study, which is substantially slower.

The saved paper-level numbers can be checked from the scenario files in `results`. The principal result groups are:

- `results/mechanism`: reversal, node-depletion and remaining-route-pressure analyses
- `results/heldout`: six-network held-out evaluation
- `results/baselines`: nine-controller comparison on the same 84 scenarios
- `results/ablation`: view and rule ablations
- `results/topology`: 30-topology transfer and adverse-tail audits
- `results/static_od`: public static-OD replay and comparator results
- `results/k7`: frozen 18-network K7 holdout
- `results/dynamic_od`: chronological measured-OD replay

The release contains one KPF-DCC implementation. Its required
`topologyPreinitialGate` setting records the configuration used by each
experiment: enabled for the synthetic held-out and ablation cohorts, and
disabled for the 30-topology transfer. K7 is an additional seven-field
pre-initial screen, not a second KPF-DCC model. Development-only alternatives
and discarded parameter versions are not included.

Run the full saved-output audit with:

```text
python tests/validate_results.py
```

Recompute the measured-OD statistics from the released scenario and
trajectory tables with:

```text
python code/analysis/analyze_sequential_measured_od_k7.py
```

## Measured traffic data

The original Abilene and GEANT traffic archives are third-party data and are not redistributed in this repository. `DATA_SOURCES.md` records their sources, expected filenames and SHA-256 checksums. The fixed replay timestamps are included in `data/anchors`, and the complete scenario and trajectory outputs are included in `results/dynamic_od`.

To rerun the measured-OD replay, obtain the source archives, verify their checksums and extract them under `data/raw` as described in `DATA_SOURCES.md`. The replay uses successive measured matrices; Abilene advances in five-minute windows and GEANT in fifteen-minute windows.

## Reproducing long runs

The release preserves the original experiment functions and frozen protocol records. Full controller runs can take hours and write substantial output. Use a new output directory and keep the released `results` directory unchanged. The scripts refuse to overwrite several frozen outputs by design.

## Data and code availability statement

A suitable manuscript statement after the repository has received a permanent archive DOI is:

> Code, fixed inputs, analysis scripts, scenario-level outputs and measured-OD replay anchors are available at [repository DOI]. The original Abilene and GEANT traffic archives are available from their cited public sources and are not redistributed; source filenames and SHA-256 checksums are provided in the repository.

Replace `[repository DOI]` only after the Zenodo record is published.

## License and citation

The original software in this repository is released under the MIT License; see `LICENSE`. Third-party network and traffic data remain subject to their original terms and are not relicensed here.

Citation metadata are provided in `CITATION.cff`. The repository DOI can be added after the first permanent archive is published.
