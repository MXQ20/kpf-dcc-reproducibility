#!/usr/bin/env python3
"""Validate the released KPF-DCC inputs and saved numerical results.

This is a read-only check apart from writing ``tests/VALIDATION_REPORT.md``.
It does not rerun the MATLAB controller experiments.
"""

from __future__ import annotations

import csv
import hashlib
import json
import math
import sys
from pathlib import Path
from typing import Iterable


ROOT = Path(__file__).resolve().parents[1]
REPORT = ROOT / "tests" / "VALIDATION_REPORT.md"
TOL = 1.0e-9

checks: list[tuple[bool, str, str]] = []
notes: list[str] = []


def add(ok: bool, name: str, detail: str) -> None:
    checks.append((bool(ok), name, detail))


def close(actual: float, expected: float, tolerance: float = TOL) -> bool:
    return math.isclose(actual, expected, rel_tol=tolerance, abs_tol=tolerance)


def check_close(
    name: str, actual: float, expected: float, tolerance: float = TOL
) -> None:
    add(
        close(actual, expected, tolerance),
        name,
        f"observed={actual:.12g}; expected={expected:.12g}",
    )


def read_csv(relative: str) -> list[dict[str, str]]:
    path = ROOT / relative
    with path.open("r", encoding="utf-8-sig", newline="") as handle:
        return list(csv.DictReader(handle))


def read_json(relative: str):
    with (ROOT / relative).open("r", encoding="utf-8-sig") as handle:
        return json.load(handle)


def mean(rows: Iterable[dict[str, str]], column: str) -> float:
    values = [float(row[column]) for row in rows]
    return sum(values) / len(values)


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as handle:
        for chunk in iter(lambda: handle.read(1024 * 1024), b""):
            digest.update(chunk)
    return digest.hexdigest().upper()


def average_ranks(values: list[float]) -> list[float]:
    order = sorted(range(len(values)), key=values.__getitem__)
    ranks = [0.0] * len(values)
    start = 0
    while start < len(order):
        stop = start + 1
        while stop < len(order) and values[order[stop]] == values[order[start]]:
            stop += 1
        rank = (start + 1 + stop) / 2.0
        for position in range(start, stop):
            ranks[order[position]] = rank
        start = stop
    return ranks


def pearson(x: list[float], y: list[float]) -> float:
    xbar = sum(x) / len(x)
    ybar = sum(y) / len(y)
    numerator = sum((a - xbar) * (b - ybar) for a, b in zip(x, y))
    denominator = math.sqrt(
        sum((a - xbar) ** 2 for a in x) * sum((b - ybar) ** 2 for b in y)
    )
    return numerator / denominator


def validate_required_files() -> None:
    required = [
        "README.md",
        "DATA_SOURCES.md",
        "ENVIRONMENT.md",
        "CODE_MANIFEST.csv",
        "requirements.txt",
        "RUN_SMOKE_TEST.m",
        "code/controller/henon_step24at_current_od_core.m",
        "code/controller/henon_step24at_ensemble_guard_core.m",
        "code/controller/henon_ensemble_guard_holdout_driver.m",
        "code/analysis/run_sequential_measured_od_k7.m",
        "data/inputs/Step14_OD_demand_injection_and_routing_response.mat",
        "data/inputs/Step18_five_signal_source_ablation_cascade.mat",
        "data/inputs/Step19_multinode_trigger_postforcing_causal_test.mat",
        "data/inputs/henon_continuation_ensemble_holdout_synthetic_h01_h06.mat",
    ]
    missing = [relative for relative in required if not (ROOT / relative).is_file()]
    add(not missing, "Required release files", "missing=" + (", ".join(missing) or "none"))

    topology_files = list((ROOT / "data" / "inputs" / "topologies").glob("*.json"))
    add(
        len(topology_files) == 30,
        "Published topology inventory",
        f"JSON files={len(topology_files)}; expected=30",
    )


def validate_json() -> None:
    json_files = sorted((ROOT / "results").rglob("*.json"))
    failures: list[str] = []
    for path in json_files:
        try:
            with path.open("r", encoding="utf-8-sig") as handle:
                json.load(handle)
        except (OSError, UnicodeError, json.JSONDecodeError) as error:
            failures.append(f"{path.relative_to(ROOT)}: {error}")
    add(
        bool(json_files) and not failures,
        "Result JSON syntax",
        f"parsed={len(json_files)}; failures=" + ("; ".join(failures) or "0"),
    )


def validate_manifest() -> None:
    rows = read_csv("CODE_MANIFEST.csv")
    failures: list[str] = []
    for row in rows:
        relative = Path(row["Path"])
        path = ROOT / relative
        try:
            path.resolve().relative_to(ROOT.resolve())
        except ValueError:
            failures.append(f"unsafe path {relative}")
            continue
        if not path.is_file():
            failures.append(f"missing {relative}")
            continue
        if path.stat().st_size != int(row["Bytes"]):
            failures.append(f"size mismatch {relative}")
        elif sha256(path) != row["SHA256"].upper():
            failures.append(f"hash mismatch {relative}")
    add(bool(rows) and not failures, "Release manifest hashes",
        f"verified={len(rows)}; failures=" + ("; ".join(failures) or "0"))


def validate_fixed_input_hashes() -> None:
    expected = {
        "data/inputs/Step14_OD_demand_injection_and_routing_response.mat":
            "C1236E0E0D39AF6B4D0C1454253B019C9BAFD6824F60EB799BBF81C30B56BA99",
        "data/inputs/Step18_five_signal_source_ablation_cascade.mat":
            "F1ED961BBAE201E36C8577656DC08C9278486B746ABA07B34C20412255A1B2AA",
        "data/inputs/Step19_multinode_trigger_postforcing_causal_test.mat":
            "AEBBCE955273A27A80173C289B7F653C438906013BC1C11B9A2A7FB8315CF56F",
        "data/inputs/henon_continuation_ensemble_holdout_synthetic_h01_h06.mat":
            "240D804CC0633879ABE90CA038146ED8A16F0C9C073B277ED34F08B0F758BE7B",
    }
    for relative, wanted in expected.items():
        path = ROOT / relative
        observed = sha256(path) if path.is_file() else "MISSING"
        add(observed == wanted, f"Frozen input hash: {Path(relative).name}", observed)

    core_paths = [
        ROOT / "code" / "controller" / "henon_step24at_current_od_core.m",
        ROOT / "code" / "controller" / "henon_step24at_ensemble_guard_core.m",
        ROOT / "code" / "analysis" / "henon_step24at_sequence_core.m",
    ]
    for path in core_paths:
        if path.is_file():
            notes.append(f"`{path.relative_to(ROOT)}`: `{sha256(path)}`")


def validate_row_counts() -> None:
    expected = {
        "results/heldout/r11_scenario_results.csv": 42,
        "results/heldout/r12_scenario_results.csv": 42,
        "results/ablation/scenario_policy_results.csv": 1680,
        "results/ablation/structural_paired_scenarios.csv": 1260,
        "results/topology/scenario_results_all.csv": 420,
        "results/topology/mask_swap_all_420.csv": 420,
        "results/k7/all_scenarios.csv": 252,
        "results/k7/controller_arm_results.csv": 1008,
        "results/static_od/scenario_results.csv": 28,
        "results/dynamic_od/abilene/scenario_results.csv": 48,
        "results/dynamic_od/abilene/trajectory_results.csv": 1728,
        "results/dynamic_od/geant/scenario_results.csv": 48,
        "results/dynamic_od/geant/trajectory_results.csv": 576,
        "results/mechanism/depletion/node_depletion_scenarios.csv": 4320,
        "results/mechanism/route_pressure/remaining_route_pressure_scenarios.csv": 4320,
    }
    mismatches: list[str] = []
    for relative, wanted in expected.items():
        path = ROOT / relative
        observed = len(read_csv(relative)) if path.is_file() else -1
        if observed != wanted:
            mismatches.append(f"{relative}: {observed} (expected {wanted})")
    add(not mismatches, "Scenario and trajectory row counts", "; ".join(mismatches) or "all 14 files match")

    for network in ("abilene", "geant"):
        rows = read_csv(f"data/anchors/{network}_anchors.csv")
        add(len(rows) == 24, f"{network.title()} replay anchors", f"rows={len(rows)}; expected=24")


def validate_heldout() -> None:
    rows = read_csv("results/heldout/r11_scenario_results.csv")
    rows += read_csv("results/heldout/r12_scenario_results.csv")
    check_close("Held-out Uniform failed-node mean", mean(rows, "UniformFailure"), 0.027619047619047626)
    check_close("Held-out KPF-DCC failed-node mean", mean(rows, "FullKPFFailure"), 0.008690476190476195)
    check_close("Held-out Uniform service-loss mean", mean(rows, "UniformServiceLoss"), 0.05341319925258497)
    check_close("Held-out KPF-DCC service-loss mean", mean(rows, "FullKPFServiceLoss"), 0.01757074555360321)

    jointly_nonworse = sum(
        float(row["FullKPFFailure"]) <= float(row["UniformFailure"]) + 1e-10
        and float(row["FullKPFServiceLoss"]) <= float(row["UniformServiceLoss"]) + 1e-10
        for row in rows
    )
    exact_ties = sum(
        abs(float(row["FullKPFFailure"]) - float(row["UniformFailure"])) <= 1e-10
        and abs(float(row["FullKPFServiceLoss"]) - float(row["UniformServiceLoss"])) <= 1e-10
        for row in rows
    )
    add(jointly_nonworse == 82, "Held-out jointly non-worse scenarios", f"observed={jointly_nonworse}; expected=82")
    add(exact_ties == 40, "Held-out exact ties", f"observed={exact_ties}; expected=40")


def validate_ablations() -> None:
    view_rows = read_csv("results/ablation/full_vs_ablation.csv")
    no_kpf = next(row for row in view_rows if row["AblationPolicy"] == "no-KPF")
    failure_penalty = 100.0 * (
        float(no_kpf["AblationFailureMean"]) - float(no_kpf["FullKPFFailureMean"])
    )
    service_penalty = 100.0 * (
        float(no_kpf["AblationServiceLossMean"]) - float(no_kpf["FullKPFServiceLossMean"])
    )
    check_close("No-KPF failed-node penalty (percentage points)", failure_penalty, 2.052380952380952)
    check_close("No-KPF service-loss penalty (percentage points)", service_penalty, 3.846632079965916)

    rule_rows = read_csv("results/ablation/structural_policy_summary.csv")
    deferred = next(row for row in rule_rows if row["Variant"] == "AlwaysDeferred")
    check_close(
        "Deferred-action failed-node penalty (percentage points)",
        100.0 * (float(deferred["VariantFailureMean"]) - float(deferred["FullFailureMean"])),
        2.561904761904762,
    )
    check_close(
        "Deferred-action service-loss penalty (percentage points)",
        100.0 * (float(deferred["VariantServiceLossMean"]) - float(deferred["FullServiceLossMean"])),
        4.851439983069849,
    )


def validate_topology_transfer() -> None:
    rows = read_csv("results/topology/scenario_results_all.csv")
    summary = read_json("results/topology/aggregate_summary.json")
    add(len({row["Network"] for row in rows}) == 30, "Topology-transfer network count", f"observed={len({row['Network'] for row in rows})}; expected=30")
    check_close("Topology Uniform failed-node mean", mean(rows, "UniformFailure"), summary["Failure"]["UniformPooledMean"])
    check_close("Topology KPF-DCC failed-node mean", mean(rows, "FullKPFFailure"), summary["Failure"]["FullKPFPooledMean"])
    check_close("Topology Uniform service-loss mean", mean(rows, "UniformServiceLoss"), summary["ServiceLoss"]["UniformPooledMean"])
    check_close("Topology KPF-DCC service-loss mean", mean(rows, "FullKPFServiceLoss"), summary["ServiceLoss"]["FullKPFPooledMean"])

    adverse = sum(
        float(row["FailureImprovement"]) < -1e-10
        or float(row["ServiceImprovement"]) < -1e-10
        for row in rows
    )
    joint_adverse = sum(
        float(row["FailureImprovement"]) < -1e-10
        and float(row["ServiceImprovement"]) < -1e-10
        for row in rows
    )
    exact = sum(
        abs(float(row["FailureImprovement"])) <= 1e-10
        and abs(float(row["ServiceImprovement"])) <= 1e-10
        for row in rows
    )
    add(adverse == summary["AnyStrictNegativeCount"] == 19, "Topology either-endpoint adverse cases", f"observed={adverse}; expected=19")
    add(joint_adverse == summary["JointAdverseCount"] == 16, "Topology jointly adverse cases", f"observed={joint_adverse}; expected=16")
    add(exact == summary["BothExactTieCount"] == 236, "Topology exact ties", f"observed={exact}; expected=236")


def validate_k7() -> None:
    rows = read_csv("results/k7/all_scenarios.csv")
    add(len({row["NetworkID"] for row in rows}) == 18, "K7 holdout network count", f"observed={len({row['NetworkID'] for row in rows})}; expected=18")
    single_adverse = sum(
        float(row["SingleKPFFailure"]) > float(row["UniformFailure"]) + 1e-10
        or float(row["SingleKPFServiceLoss"]) > float(row["UniformServiceLoss"]) + 1e-10
        for row in rows
    )
    ensemble_adverse = sum(
        float(row["EnsembleK7Failure"]) > float(row["UniformFailure"]) + 1e-10
        or float(row["EnsembleK7ServiceLoss"]) > float(row["UniformServiceLoss"]) + 1e-10
        for row in rows
    )
    add(single_adverse == 9, "Single-field adverse cases in K7 holdout", f"observed={single_adverse}; expected=9")
    add(ensemble_adverse == 0, "K7 adverse cases in synthetic holdout", f"observed={ensemble_adverse}; expected=0")
    check_close("Single-field mean failed-node benefit (percentage points)", 100.0 * (mean(rows, "UniformFailure") - mean(rows, "SingleKPFFailure")), 7.007936507936508)
    check_close("K7 mean failed-node benefit (percentage points)", 100.0 * (mean(rows, "UniformFailure") - mean(rows, "EnsembleK7Failure")), 5.742063492063492)
    check_close("Single-field mean service benefit (percentage points)", 100.0 * (mean(rows, "UniformServiceLoss") - mean(rows, "SingleKPFServiceLoss")), 12.542175620270463)
    check_close("K7 mean service benefit (percentage points)", 100.0 * (mean(rows, "UniformServiceLoss") - mean(rows, "EnsembleK7ServiceLoss")), 9.909416682134449)
    action_scenarios = sum(int(float(row["EnsembleK7Actions"])) > 0 for row in rows)
    add(action_scenarios == 245, "K7 scenarios with an action", f"observed={action_scenarios}; expected=245")


def validate_static_od() -> None:
    rows = read_csv("results/static_od/method_summary.csv")
    by_method = {row["Method"]: row for row in rows}
    expected = {
        "Uniform": (0.125357142857143, 0.245670131077014),
        "Minimax": (0.0364285714285714, 0.0924747585118433),
        "CF-3": (0.0328571428571429, 0.0779143694379065),
        "KPF-DCC": (0.0320238095238095, 0.0810346600706365),
    }
    for method, (failure, service) in expected.items():
        check_close(f"Static-OD {method} failed-node mean", float(by_method[method]["MeanFailureFraction"]), failure)
        check_close(f"Static-OD {method} service-loss mean", float(by_method[method]["MeanServiceLossFraction"]), service)
    add(int(by_method["KPF-DCC"]["AnyEndpointAdverseCount"]) == 3, "Static-OD KPF-DCC adverse cases", f"observed={by_method['KPF-DCC']['AnyEndpointAdverseCount']}; expected=3")
    add(int(by_method["CF-3"]["AnyEndpointAdverseCount"]) == 2, "Static-OD CF-3 adverse cases", f"observed={by_method['CF-3']['AnyEndpointAdverseCount']}; expected=2")


def validate_heldout_baselines() -> None:
    expected_rows = {
        "results/baselines/static_and_wf1_scenarios.csv": 84,
        "results/baselines/wf3_cf3_scenarios.csv": 84,
        "results/baselines/od3_scenarios.csv": 84,
        "data/reference/kpf_dev_reference.csv": 210,
    }
    for relative, expected in expected_rows.items():
        observed = len(read_csv(relative))
        add(observed == expected, f"Released table rows: {Path(relative).name}",
            f"observed={observed}; expected={expected}")

    summary = read_csv("results/baselines/all_methods_summary.csv")
    add(len(summary) == 10, "Held-out comparator roster",
        f"observed={len(summary)} methods; expected=10")
    by_method = {row["Method"]: row for row in summary}
    expected = {
        "Uniform foundation": (0.0276190476190476, 0.053413199252585),
        "Minimax": (0.00714285714285714, 0.0144338916811125),
        "CF-3": (0.00714285714285715, 0.0144986407857184),
        "Full KPF": (0.00869047619047619, 0.0175707455536032),
    }
    for method, (failure, service) in expected.items():
        add(method in by_method, f"Held-out comparator present: {method}",
            "present" if method in by_method else "missing")
        if method in by_method:
            check_close(f"{method} pooled failed-node fraction",
                        float(by_method[method]["Failure"]), failure)
            check_close(f"{method} pooled service loss",
                        float(by_method[method]["ServiceLoss"]), service)


def validate_dynamic_od() -> None:
    combined = read_json("results/dynamic_od/sequential_measured_od_statistics.json")
    mappings = {
        "Abilene": ("abilene", 12, 1728),
        "GEANT": ("geant", 4, 576),
    }
    for label, (folder, windows, trajectory_rows) in mappings.items():
        rows = read_csv(f"results/dynamic_od/{folder}/scenario_results.csv")
        summary = combined["Networks"][label]
        add(all(int(row["WindowCount"]) == windows for row in rows), f"{label} replay window count", f"windows per sequence={windows}")
        trajectory = read_csv(f"results/dynamic_od/{folder}/trajectory_results.csv")
        add(len(trajectory) == trajectory_rows, f"{label} trajectory rows", f"observed={len(trajectory)}; expected={trajectory_rows}")

        for arm, prefix in (("Standard KPF-DCC", "Single"), ("KPF-DCC with K7", "Ensemble")):
            arm_summary = summary["Arms"][arm]
            check_close(f"{label} {arm} failed-node benefit", mean(rows, f"{prefix}FailureImprovement"), arm_summary["FailureBenefit"])
            check_close(f"{label} {arm} service-loss benefit", mean(rows, f"{prefix}ServiceImprovement"), arm_summary["ServiceBenefit"])
            adverse = sum(int(float(row[f"{prefix}EitherAdverse"])) for row in rows)
            add(adverse == arm_summary["EitherAdverseCount"], f"{label} {arm} adverse sequences", f"observed={adverse}; expected={arm_summary['EitherAdverseCount']}")

    # These are the values reported in the current manuscript Results.
    abilene = combined["Networks"]["Abilene"]["Arms"]
    geant = combined["Networks"]["GEANT"]["Arms"]
    add(abilene["Standard KPF-DCC"]["EitherAdverseCount"] == 9 and abilene["KPF-DCC with K7"]["EitherAdverseCount"] == 3, "Manuscript Abilene adverse-sequence counts", "9/48 to 3/48")
    add(geant["Standard KPF-DCC"]["EitherAdverseCount"] == 9 and geant["KPF-DCC with K7"]["EitherAdverseCount"] == 3, "Manuscript GEANT adverse-sequence counts", "9/48 to 3/48")


def validate_mechanism_audits() -> None:
    depletion = read_csv("results/mechanism/depletion/node_depletion_scenarios.csv")
    independent = [float(row["OutcomeDeltaPP"]) for row in depletion if row["Trigger"] == "Independent"]
    cluster = [float(row["OutcomeDeltaPP"]) for row in depletion if row["Trigger"] == "Cluster"]
    check_close("Raw reversal contrast after independent strike (pp)", sum(independent) / len(independent), 6.27962962962963)
    check_close("Raw reversal contrast after cluster strike (pp)", sum(cluster) / len(cluster), -6.28194444444444)

    pressure = read_csv("results/mechanism/route_pressure/remaining_route_pressure_scenarios.csv")
    x = [float(row["DeltaPressure"]) for row in pressure]
    y = [float(row["OutcomeDeltaPP"]) for row in pressure]
    rho = pearson(average_ranks(x), average_ranks(y))
    check_close("Remaining-route pressure Spearman rho", rho, 0.322445, 1e-6)
    pairs = [(a, b) for a, b in zip(x, y) if a != 0.0 and b != 0.0]
    direction = sum((a > 0) == (b > 0) for a, b in pairs) / len(pairs)
    check_close("Remaining-route pressure direction accuracy", direction, 0.711094, 1e-6)


def write_report() -> int:
    passed = sum(ok for ok, _, _ in checks)
    failed = len(checks) - passed
    lines = [
        "# Validation report",
        "",
        "This report checks the released files and saved outputs. It does not rerun the long MATLAB controller experiments.",
        "",
        f"**Overall: {'PASS' if failed == 0 else 'FAIL'} ({passed}/{len(checks)} checks passed)**",
        "",
        "## Checks",
        "",
        "| Status | Check | Detail |",
        "|---|---|---|",
    ]
    for ok, name, detail in checks:
        escaped = detail.replace("|", "\\|").replace("\n", " ")
        lines.append(f"| {'PASS' if ok else 'FAIL'} | {name} | {escaped} |")
    lines.extend(["", "## Current controller hashes", ""])
    lines.extend(f"- {note}" for note in notes)
    lines.extend(
        [
            "",
            "The controller hashes are recorded rather than compared with historical development hashes because the public package may consolidate path handling and explicit experiment configuration without changing the frozen result files.",
            "",
        ]
    )
    REPORT.write_text("\n".join(lines), encoding="utf-8")
    print(f"{'PASS' if failed == 0 else 'FAIL'}: {passed}/{len(checks)} checks passed")
    print(f"Report: {REPORT}")
    if failed:
        for _, name, detail in (item for item in checks if not item[0]):
            print(f"FAILED: {name}: {detail}")
    return 0 if failed == 0 else 1


def main() -> int:
    validate_required_files()
    validate_json()
    validate_manifest()
    validate_fixed_input_hashes()
    validate_row_counts()
    validate_heldout()
    validate_ablations()
    validate_topology_transfer()
    validate_k7()
    validate_static_od()
    validate_heldout_baselines()
    validate_dynamic_od()
    validate_mechanism_audits()
    return write_report()


if __name__ == "__main__":
    sys.exit(main())
