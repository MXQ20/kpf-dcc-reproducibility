# Tested environment

The released MATLAB code was checked with MATLAB R2025a on 64-bit Windows 11.
The saved-output analyses were checked with Python 3.11.9 and NumPy 2.4.6.

The main numerical dependencies are:

- MATLAB R2025a;
- functions for graph construction, shortest-path distances and table I/O;
- Python 3.11 or later for the released validation scripts;
- NumPy 2.4.6 for the measured-OD bootstrap analysis.

The long controller experiments were run on an Intel Core i7-14700HX system
with 16 GB RAM. Full runs are deterministic under the released fixed inputs
and seeds, but wall-clock timings depend on hardware and concurrent workload.

Quick checks:

```matlab
RUN_SMOKE_TEST
```

```text
python tests/validate_results.py
python code/analysis/analyze_holdout.py
python code/analysis/analyze_sequential_measured_od_k7.py
```

The measured-OD replay additionally requires the third-party Abilene and
GEANT archives described in `DATA_SOURCES.md`.
