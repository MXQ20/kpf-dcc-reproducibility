"""Audit the frozen multi-window measured-OD replay.

This script reads controller outputs only; it does not rerun or modify them.
"""

from __future__ import annotations

import csv
import json
import argparse
from collections import defaultdict
from datetime import datetime
from pathlib import Path

import numpy as np


PACKAGE_ROOT = Path(__file__).resolve().parents[2]
FORMAL = PACKAGE_ROOT / "results" / "dynamic_od"
ANALYSIS = PACKAGE_ROOT / "tests" / "output" / "dynamic_od_analysis"
NETWORKS = ("abilene", "geant")
ARMS = {
    "Standard KPF-DCC": ("SingleKPF", "Single"),
    "KPF-DCC with K7": ("EnsembleK7", "Ensemble"),
}
TOLERANCE = 1.0e-10
BOOTSTRAP_REPLICATES = 10_000
BOOTSTRAP_SEED = 20_261_126


def load_csv(path: Path) -> list[dict[str, str]]:
    with path.open(newline="", encoding="utf-8-sig") as handle:
        return list(csv.DictReader(handle))


def vector(rows: list[dict[str, str]], column: str) -> np.ndarray:
    return np.asarray([float(row[column]) for row in rows], dtype=float)


def upper_cvar95(values: np.ndarray) -> float:
    ordered = np.sort(np.asarray(values, dtype=float))
    count = max(1, int(np.ceil(0.05 * ordered.size)))
    return float(ordered[-count:].mean())


def paired_day_bootstrap(
    rows: list[dict[str, str]], failure_benefit: np.ndarray,
    service_benefit: np.ndarray, rng: np.random.Generator,
) -> dict[str, list[float]]:
    day_to_indices: dict[str, list[int]] = defaultdict(list)
    for index, row in enumerate(rows):
        day = datetime.fromisoformat(row["AnchorTime"]).date().isoformat()
        day_to_indices[day].append(index)
    blocks = [np.asarray(day_to_indices[day], dtype=int) for day in sorted(day_to_indices)]
    assert len(blocks) == 24 and all(len(block) == 2 for block in blocks)
    sampled_failure = np.empty(BOOTSTRAP_REPLICATES)
    sampled_service = np.empty(BOOTSTRAP_REPLICATES)
    for replicate in range(BOOTSTRAP_REPLICATES):
        selected = rng.integers(0, len(blocks), size=len(blocks))
        indices = np.concatenate([blocks[item] for item in selected])
        sampled_failure[replicate] = failure_benefit[indices].mean()
        sampled_service[replicate] = service_benefit[indices].mean()
    return {
        "FailureBenefitCI95": np.quantile(sampled_failure, [0.025, 0.975]).tolist(),
        "ServiceBenefitCI95": np.quantile(sampled_service, [0.025, 0.975]).tolist(),
    }


def summarize_arm(
    rows: list[dict[str, str]], outcome_prefix: str, audit_prefix: str,
    rng: np.random.Generator,
) -> dict[str, object]:
    uniform_failure = vector(rows, "UniformFailure")
    uniform_service = vector(rows, "UniformServiceLoss")
    failure = vector(rows, f"{outcome_prefix}Failure")
    service = vector(rows, f"{outcome_prefix}ServiceLoss")
    if outcome_prefix == "SingleKPF":
        arm_failure_auc = vector(rows, "SingleFailureAUC")
        arm_service_auc = vector(rows, "SingleServiceAUC")
    else:
        arm_failure_auc = vector(rows, "EnsembleFailureAUC")
        arm_service_auc = vector(rows, "EnsembleServiceAUC")
    uniform_failure_auc = vector(rows, "UniformFailureAUC")
    uniform_service_auc = vector(rows, "UniformServiceAUC")
    failure_benefit = uniform_failure - failure
    service_benefit = uniform_service - service
    failure_auc_benefit = uniform_failure_auc - arm_failure_auc
    service_auc_benefit = uniform_service_auc - arm_service_auc
    failure_harm = -failure_benefit
    service_harm = -service_benefit
    either = (failure_harm > TOLERANCE) | (service_harm > TOLERANCE)
    joint = (failure_harm > TOLERANCE) & (service_harm > TOLERANCE)
    bootstrap = paired_day_bootstrap(rows, failure_benefit, service_benefit, rng)
    return {
        "ScenarioCount": len(rows),
        "FailureMean": float(failure.mean()),
        "ServiceLossMean": float(service.mean()),
        "FailureBenefit": float(failure_benefit.mean()),
        "ServiceBenefit": float(service_benefit.mean()),
        "FailureAUCBenefit": float(failure_auc_benefit.mean()),
        "ServiceAUCBenefit": float(service_auc_benefit.mean()),
        **bootstrap,
        "EitherAdverseCount": int(either.sum()),
        "JointAdverseCount": int(joint.sum()),
        "WorstFailureHarm": float(failure_harm.max()),
        "WorstServiceHarm": float(service_harm.max()),
        "FailureHarmCVaR95": upper_cvar95(failure_harm),
        "ServiceHarmCVaR95": upper_cvar95(service_harm),
        "ActionScenarioCount": int((vector(rows, f"{audit_prefix}Actions") > 0).sum()),
        "AbstentionScenarioCount": int((vector(rows, f"{audit_prefix}Abstentions") > 0).sum()),
        "MeanUsedBudget": float(vector(rows, f"{audit_prefix}UsedBudget").mean()),
        "MeanRuntimeSeconds": float(vector(rows, f"{audit_prefix}RuntimeSeconds").mean()),
    }


def audit_trajectory(path: Path, expected_windows: int) -> dict[str, object]:
    rows = load_csv(path)
    groups: dict[tuple[str, str], list[dict[str, str]]] = defaultdict(list)
    for row in rows:
        groups[(row["TrajectoryScenario"], row["TrajectoryArm"])].append(row)
    monotonic_violations = 0
    timestamp_order_violations = 0
    for group in groups.values():
        assert len(group) == expected_windows
        failures = np.asarray([float(row["TrajectoryFailure"]) for row in group])
        times = [datetime.fromisoformat(row["TrajectoryTime"]) for row in group]
        monotonic_violations += int(np.sum(np.diff(failures) < -TOLERANCE))
        timestamp_order_violations += int(any(a >= b for a, b in zip(times, times[1:])))
    return {
        "TrajectoryRowCount": len(rows),
        "TrajectoryCount": len(groups),
        "FailureMonotonicityViolations": monotonic_violations,
        "TimestampOrderViolations": timestamp_order_violations,
    }


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Recompute the measured-OD replay summaries from saved outputs."
    )
    parser.add_argument("--input", type=Path, default=FORMAL)
    parser.add_argument("--output", type=Path, default=ANALYSIS)
    arguments = parser.parse_args()
    formal = arguments.input.resolve()
    analysis = arguments.output.resolve()
    analysis.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(BOOTSTRAP_SEED)
    report: dict[str, object] = {
        "Protocol": "sequential-measured-od-k7-v1",
        "Tolerance": TOLERANCE,
        "BootstrapReplicates": BOOTSTRAP_REPLICATES,
        "BootstrapSeed": BOOTSTRAP_SEED,
        "BootstrapUnit": "whole observed day, paired across arms",
        "Networks": {},
    }
    for network in NETWORKS:
        rows = load_csv(formal / network / "scenario_results.csv")
        assert len(rows) == 48
        anchor_days = {datetime.fromisoformat(row["AnchorTime"]).date() for row in rows}
        assert len(anchor_days) == 24
        assert max(vector(rows, "MaximumInputTotalODMismatch")) <= 100 * TOLERANCE
        expected_windows = int(rows[0]["WindowCount"])
        network_report: dict[str, object] = {
            "ScenarioCount": len(rows),
            "AnchorCount": len(anchor_days),
            "WindowCount": expected_windows,
            "UniformFailureMean": float(vector(rows, "UniformFailure").mean()),
            "UniformServiceLossMean": float(vector(rows, "UniformServiceLoss").mean()),
            "TrajectoryAudit": audit_trajectory(
                formal / network / "trajectory_results.csv", expected_windows
            ),
            "Arms": {},
        }
        for arm, (outcome_prefix, audit_prefix) in ARMS.items():
            network_report["Arms"][arm] = summarize_arm(
                rows, outcome_prefix, audit_prefix, rng
            )
        report["Networks"][rows[0]["Network"]] = network_report

    (analysis / "sequential_measured_od_statistics.json").write_text(
        json.dumps(report, indent=2), encoding="utf-8"
    )
    lines = [
        "# Multi-window measured-OD replay audit",
        "",
        f"Paired day-block bootstrap: {BOOTSTRAP_REPLICATES:,} replicates; seed {BOOTSTRAP_SEED}.",
        "All benefits are relative to the matched Uniform arm at the 60-minute endpoint.",
        "",
    ]
    for network, network_report in report["Networks"].items():
        lines.extend([f"## {network}", ""])
        lines.append(
            f"- Sequence design: {network_report['ScenarioCount']} paired sequences; "
            f"{network_report['WindowCount']} future measured-OD windows per sequence."
        )
        for arm, result in network_report["Arms"].items():
            f_ci = result["FailureBenefitCI95"]
            s_ci = result["ServiceBenefitCI95"]
            lines.append(
                f"- {arm}: final failure benefit {100*result['FailureBenefit']:.3f} pp "
                f"(95% CI {100*f_ci[0]:.3f} to {100*f_ci[1]:.3f}); final service benefit "
                f"{100*result['ServiceBenefit']:.3f} pp (95% CI {100*s_ci[0]:.3f} to "
                f"{100*s_ci[1]:.3f}); trajectory-mean benefit "
                f"{100*result['FailureAUCBenefit']:.3f}/{100*result['ServiceAUCBenefit']:.3f} pp; "
                f"adverse {result['EitherAdverseCount']}/48 (joint "
                f"{result['JointAdverseCount']}/48); worst harm "
                f"{100*result['WorstFailureHarm']:.3f}/{100*result['WorstServiceHarm']:.3f} pp; "
                f"CVaR95 {100*result['FailureHarmCVaR95']:.3f}/"
                f"{100*result['ServiceHarmCVaR95']:.3f} pp."
            )
        audit = network_report["TrajectoryAudit"]
        lines.append(
            f"- Trajectory audit: {audit['FailureMonotonicityViolations']} failure-monotonicity "
            f"violations and {audit['TimestampOrderViolations']} timestamp-order violations."
        )
        lines.append("")
    (analysis / "sequential_measured_od_statistics.md").write_text(
        "\n".join(lines) + "\n", encoding="utf-8"
    )


if __name__ == "__main__":
    main()
