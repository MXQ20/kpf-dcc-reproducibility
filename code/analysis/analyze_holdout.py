from __future__ import annotations

import argparse
import csv
import json
import math
import random
from collections import Counter
from pathlib import Path
from statistics import mean


TOL = 1.0e-10
BOOTSTRAP_SEED = 20261113
BOOTSTRAP_REPLICATES = 10_000
EXPECTED_NETWORKS = 18
EXPECTED_SCENARIOS_PER_NETWORK = 14
EXPECTED_TOPOLOGY_COUNTS = {"ER": 6, "WS": 6, "BA": 6}
EXPECTED_HOLDOUT_IDS = {f"H{index:02d}" for index in range(1, 7)}
CONTROLLERS = ("SingleKPF", "EnsembleK7")
ALL_ARMS = ("NoDefense", "Uniform", "SingleKPF", "EnsembleK7")
EXPECTED_TRIGGERS = ("Independent chaos", "Cluster-Laplacian chaos")
EXPECTED_FORCINGS = (
    "Uniform all-pairs OD",
    "Independent chaos",
    "Cluster-Laplacian chaos",
    "Mixed independent-cluster chaos",
    "Centrality-localized chaos",
    "Temporal-burst chaos",
    "Signed-dual-lobe chaos",
)
EXPECTED_SCENARIO_KEYS = {
    (trigger, forcing)
    for trigger in EXPECTED_TRIGGERS
    for forcing in EXPECTED_FORCINGS
}
PACKAGE_ROOT = Path(__file__).resolve().parents[2]
EXPECTED_SCENARIO_COLUMNS = (
    "NetworkID",
    "HoldoutID",
    "Topology",
    "NetworkSeed",
    "MappingSeed",
    "NodeCount",
    "SnapshotPosition",
    "Trigger",
    "Forcing",
    "NoDefenseFailure",
    "NoDefenseServiceLoss",
    "UniformFailure",
    "UniformServiceLoss",
    "SingleKPFFailure",
    "SingleKPFServiceLoss",
    "EnsembleK7Failure",
    "EnsembleK7ServiceLoss",
    "NoDefenseRuntimeSeconds",
    "UniformRuntimeSeconds",
    "SingleKPFRuntimeSeconds",
    "EnsembleK7RuntimeSeconds",
    "SingleKPFActions",
    "SingleKPFUsedBudget",
    "SingleKPFAbstentions",
    "SingleKPFSelectedCandidate",
    "SingleKPFPreinitialCandidate",
    "SingleKPFPreinitialBudget",
    "SingleKPFCertificateEvaluations",
    "SingleKPFScreenEvaluations",
    "SingleKPFRejectedCandidates",
    "EnsembleK7Actions",
    "EnsembleK7UsedBudget",
    "EnsembleK7Abstentions",
    "EnsembleK7SelectedCandidate",
    "EnsembleK7PreinitialCandidate",
    "EnsembleK7PreinitialBudget",
    "EnsembleK7CertificateEvaluations",
    "EnsembleScreenEvaluations",
    "EnsembleRejectedCandidates",
    "EnsembleScreenedCandidateAppearances",
)


def read_csv(path: Path) -> list[dict[str, str]]:
    if not path.is_file():
        raise RuntimeError(f"Missing CSV: {path}")
    with path.open("r", encoding="utf-8-sig", newline="") as handle:
        return list(csv.DictReader(handle))


def write_csv(
    path: Path,
    rows: list[dict[str, object]],
    fieldnames: tuple[str, ...] | None = None,
) -> None:
    if rows:
        columns = list(rows[0])
    elif fieldnames:
        columns = list(fieldnames)
    else:
        raise RuntimeError(f"Refusing to write schema-free empty CSV: {path}")
    path.parent.mkdir(parents=True, exist_ok=True)
    with path.open("w", encoding="utf-8-sig", newline="") as handle:
        writer = csv.DictWriter(handle, fieldnames=columns)
        writer.writeheader()
        writer.writerows(rows)


def percentile(values: list[float], p: float) -> float:
    ordered = sorted(values)
    if not ordered:
        return math.nan
    position = (len(ordered) - 1) * p
    lower = math.floor(position)
    upper = math.ceil(position)
    if lower == upper:
        return ordered[lower]
    fraction = position - lower
    return ordered[lower] * (1.0 - fraction) + ordered[upper] * fraction


def upper_tail_mean(values: list[float], p: float = 0.95) -> float:
    """Exact empirical mean over the upper (1-p) mass."""
    ordered = sorted(values, reverse=True)
    if not ordered:
        return math.nan
    mass = (1.0 - p) * len(ordered)
    if mass <= 0.0:
        return ordered[0]
    whole = int(math.floor(mass + 1.0e-12))
    fraction = mass - whole
    total = sum(ordered[:whole])
    if fraction > 1.0e-12:
        total += fraction * ordered[whole]
    return total / mass


def finite_float(row: dict[str, str], field: str) -> float:
    try:
        value = float(row[field])
    except (KeyError, TypeError, ValueError) as error:
        raise RuntimeError(f"Invalid numeric field {field!r}: {row.get(field)!r}") from error
    if not math.isfinite(value):
        raise RuntimeError(f"Non-finite numeric field {field!r}: {value!r}")
    return value


def controller_metrics(rows: list[dict[str, str]], prefix: str) -> dict[str, float]:
    failure_benefits = [
        100.0 * (float(row["UniformFailure"]) - float(row[f"{prefix}Failure"]))
        for row in rows
    ]
    service_benefits = [
        100.0
        * (
            float(row["UniformServiceLoss"])
            - float(row[f"{prefix}ServiceLoss"])
        )
        for row in rows
    ]
    failure_harms = [max(-value, 0.0) for value in failure_benefits]
    service_harms = [max(-value, 0.0) for value in service_benefits]
    adverse = [
        failure < -100.0 * TOL or service < -100.0 * TOL
        for failure, service in zip(failure_benefits, service_benefits)
    ]
    both = [
        failure < -100.0 * TOL and service < -100.0 * TOL
        for failure, service in zip(failure_benefits, service_benefits)
    ]
    jointly_non_worse = [
        failure >= -100.0 * TOL and service >= -100.0 * TOL
        for failure, service in zip(failure_benefits, service_benefits)
    ]
    exact_failure_ties = [abs(value) <= 100.0 * TOL for value in failure_benefits]
    exact_service_ties = [abs(value) <= 100.0 * TOL for value in service_benefits]
    joint_exact_ties = [
        failure_tie and service_tie
        for failure_tie, service_tie in zip(exact_failure_ties, exact_service_ties)
    ]
    actions = [float(row[f"{prefix}Actions"]) for row in rows]
    budgets = [float(row[f"{prefix}UsedBudget"]) for row in rows]
    abstentions = [float(row[f"{prefix}Abstentions"]) for row in rows]
    runtimes = [float(row[f"{prefix}RuntimeSeconds"]) for row in rows]
    decision_total = sum(actions) + sum(abstentions)
    result = {
        "ScenarioCount": float(len(rows)),
        "EitherEndpointAdverseCount": float(sum(adverse)),
        "EitherEndpointAdverseRate": mean(adverse),
        "BothEndpointsAdverseCount": float(sum(both)),
        "BothEndpointsAdverseRate": mean(both),
        "JointlyNonWorseCount": float(sum(jointly_non_worse)),
        "JointlyNonWorseRate": mean(jointly_non_worse),
        "FailureExactTieCount": float(sum(exact_failure_ties)),
        "ServiceExactTieCount": float(sum(exact_service_ties)),
        "JointExactTieCount": float(sum(joint_exact_ties)),
        "WorstFailureHarmPP": max(failure_harms),
        "WorstServiceHarmPP": max(service_harms),
        "FailureHarmP95PP": percentile(failure_harms, 0.95),
        "ServiceHarmP95PP": percentile(service_harms, 0.95),
        "FailureHarmCVaR95PP": upper_tail_mean(failure_harms),
        "ServiceHarmCVaR95PP": upper_tail_mean(service_harms),
        "MeanFailureBenefitPP": mean(failure_benefits),
        "MeanServiceBenefitPP": mean(service_benefits),
        "MeanActions": mean(actions),
        "NonzeroActionRate": mean(value > 0.0 for value in actions),
        "MeanUsedBudget": mean(budgets),
        "AnyAbstentionRate": mean(value > 0.0 for value in abstentions),
        "DecisionAbstentionShare": (
            sum(abstentions) / decision_total if decision_total > 0.0 else 0.0
        ),
        "MeanRuntimeSeconds": mean(runtimes),
        "MedianRuntimeSeconds": percentile(runtimes, 0.5),
        "P95RuntimeSeconds": percentile(runtimes, 0.95),
    }
    if prefix == "EnsembleK7":
        screen_evaluations = [float(row["EnsembleScreenEvaluations"]) for row in rows]
        rejected = [float(row["EnsembleRejectedCandidates"]) for row in rows]
        screened = [float(row["EnsembleScreenedCandidateAppearances"]) for row in rows]
        result["TotalScreenEvaluations"] = sum(screen_evaluations)
        result["RejectedCandidateRate"] = (
            sum(rejected) / sum(screened) if sum(screened) > 0.0 else 0.0
        )
    else:
        result["TotalScreenEvaluations"] = 0.0
        result["RejectedCandidateRate"] = 0.0
    return result


def collect(run_dir: Path) -> tuple[list[dict[str, str]], list[dict[str, object]]]:
    output_root = run_dir / "output" / "synthetic"
    network_dirs = sorted(path for path in output_root.glob("n??_*") if path.is_dir())
    if len(network_dirs) != EXPECTED_NETWORKS:
        raise RuntimeError(
            f"Expected {EXPECTED_NETWORKS} synthetic output folders, found "
            f"{len(network_dirs)}"
        )
    rows: list[dict[str, str]] = []
    summaries: list[dict[str, object]] = []
    expected_driver_hash: str | None = None
    expected_input_hash: str | None = None
    for network_dir in network_dirs:
        current = read_csv(network_dir / "scenario_results.csv")
        if len(current) != EXPECTED_SCENARIOS_PER_NETWORK:
            raise RuntimeError(f"{network_dir} has {len(current)} rows")
        if not current or tuple(current[0]) != EXPECTED_SCENARIO_COLUMNS:
            observed = tuple(current[0]) if current else ()
            raise RuntimeError(
                f"Scenario CSV schema changed in {network_dir}; observed={observed}"
            )
        with (network_dir / "summary.json").open("r", encoding="utf-8-sig") as handle:
            summary = json.load(handle)
        network_index = int(summary["NetworkIndex"])
        receipt_path = run_dir / "metadata" / f"job_receipt_{network_index:02d}.json"
        memory_path = (
            run_dir / "monitoring" / f"network_{network_index:02d}" / "memory_summary.json"
        )
        if not receipt_path.is_file() or not memory_path.is_file():
            raise RuntimeError(f"Missing job or memory receipt for {network_dir}")
        with receipt_path.open("r", encoding="utf-8-sig") as handle:
            job_receipt = json.load(handle)
        with memory_path.open("r", encoding="utf-8-sig") as handle:
            memory_summary = json.load(handle)
        if (
            int(job_receipt["NetworkIndex"]) != network_index
            or not bool(job_receipt["SoftwareGatePass"])
            or int(job_receipt["ScenarioRowCount"]) != EXPECTED_SCENARIOS_PER_NETWORK
            or int(job_receipt["MemorySampleCount"]) < 1
        ):
            raise RuntimeError(f"Invalid job receipt for {network_dir}")
        if int(memory_summary["SampleCount"]) != int(job_receipt["MemorySampleCount"]):
            raise RuntimeError(f"Memory sample count mismatch for {network_dir}")
        if int(memory_summary["PeakWorkingSet64"]) != int(job_receipt["PeakWorkingSet64"]):
            raise RuntimeError(f"Working-set peak mismatch for {network_dir}")
        if int(memory_summary["PeakPrivateMemorySize64"]) != int(
            job_receipt["PeakPrivateMemorySize64"]
        ):
            raise RuntimeError(f"Private-memory peak mismatch for {network_dir}")
        if not bool(summary["SoftwarePass"]):
            raise RuntimeError(f"Software gate failed: {network_dir}")
        if not bool(summary["SingleFieldSoftwarePass"]):
            raise RuntimeError(f"Single-field software gate failed: {network_dir}")
        if not bool(summary["EnsembleSoftwarePass"]):
            raise RuntimeError(f"Ensemble software gate failed: {network_dir}")
        if not bool(summary["UniqueScenarioKeyPass"]):
            raise RuntimeError(f"Scenario-key software gate failed: {network_dir}")
        if summary["EvidenceRole"] != "PROSPECTIVE_SYNTHETIC_HOLDOUT":
            raise RuntimeError(f"Evidence role mismatch: {network_dir}")
        if int(summary["PanelSize"]) != 7:
            raise RuntimeError(f"Panel mismatch: {network_dir}")
        if [int(value) for value in summary["ScreeningSnapshotPositions"]] != [6, 42, 72]:
            raise RuntimeError(f"Screening snapshots changed: {network_dir}")
        if int(summary["EvaluationSnapshotPosition"]) != 66:
            raise RuntimeError(f"Evaluation snapshot changed: {network_dir}")
        if any(row["NetworkID"] != summary["NetworkID"] for row in current):
            raise RuntimeError(f"Network ID mismatch: {network_dir}")
        scenario_keys = {(row["Trigger"], row["Forcing"]) for row in current}
        if scenario_keys != EXPECTED_SCENARIO_KEYS:
            missing = sorted(EXPECTED_SCENARIO_KEYS - scenario_keys)
            extra = sorted(scenario_keys - EXPECTED_SCENARIO_KEYS)
            raise RuntimeError(
                f"Scenario panel changed in {network_dir}; missing={missing}, extra={extra}"
            )
        driver_hash = str(summary["DriverSHA256"]).upper()
        input_hash = str(summary["InputBundleSHA256"]).upper()
        if expected_driver_hash is None:
            expected_driver_hash = driver_hash
            expected_input_hash = input_hash
        if driver_hash != expected_driver_hash:
            raise RuntimeError(f"Driver hash differs across networks: {network_dir}")
        if input_hash != expected_input_hash:
            raise RuntimeError(f"Input-bundle hash differs across networks: {network_dir}")
        runtime_pairs = (
            ("MeanNoDefenseWallSeconds", "NoDefenseRuntimeSeconds"),
            ("MeanUniformWallSeconds", "UniformRuntimeSeconds"),
            ("MeanSingleFieldWallSeconds", "SingleKPFRuntimeSeconds"),
            ("MeanEnsembleWallSeconds", "EnsembleK7RuntimeSeconds"),
        )
        for summary_field, csv_field in runtime_pairs:
            csv_mean = mean(finite_float(row, csv_field) for row in current)
            if abs(float(summary[summary_field]) - csv_mean) > 1.0e-9:
                raise RuntimeError(
                    f"Runtime summary mismatch for {csv_field} in {network_dir}"
                )
        rows.extend(current)
        summaries.append(
            {
                "NetworkID": summary["NetworkID"],
                "HoldoutID": summary["HoldoutID"],
                "Topology": summary["Topology"],
                "NetworkIndex": summary["NetworkIndex"],
                "JobWallSeconds": job_receipt["WallSeconds"],
                "MemorySampleCount": job_receipt["MemorySampleCount"],
                "PeakWorkingSet64": job_receipt["PeakWorkingSet64"],
                "PeakPrivateMemorySize64": job_receipt["PeakPrivateMemorySize64"],
                "MeanNoDefenseRuntimeSeconds": summary["MeanNoDefenseWallSeconds"],
                "MeanUniformRuntimeSeconds": summary["MeanUniformWallSeconds"],
                "MeanSingleKPFRuntimeSeconds": summary["MeanSingleFieldWallSeconds"],
                "MeanEnsembleK7RuntimeSeconds": summary["MeanEnsembleWallSeconds"],
                "TotalNoDefenseRuntimeSeconds": sum(
                    finite_float(row, "NoDefenseRuntimeSeconds") for row in current
                ),
                "TotalUniformRuntimeSeconds": sum(
                    finite_float(row, "UniformRuntimeSeconds") for row in current
                ),
                "TotalSingleKPFRuntimeSeconds": sum(
                    finite_float(row, "SingleKPFRuntimeSeconds") for row in current
                ),
                "TotalEnsembleK7RuntimeSeconds": sum(
                    finite_float(row, "EnsembleK7RuntimeSeconds") for row in current
                ),
                "DriverSHA256": summary["DriverSHA256"],
                "InputBundleSHA256": summary["InputBundleSHA256"],
            }
        )

    key_counts = Counter(
        (row["NetworkID"], row["Trigger"], row["Forcing"]) for row in rows
    )
    duplicates = [key for key, count in key_counts.items() if count != 1]
    if duplicates:
        raise RuntimeError(f"Duplicate or missing scenario keys: {duplicates[:5]}")
    topology_counts = Counter(row["Topology"] for row in rows)
    topology_network_counts = {
        topology: len({row["NetworkID"] for row in rows if row["Topology"] == topology})
        for topology in topology_counts
    }
    if topology_network_counts != EXPECTED_TOPOLOGY_COUNTS:
        raise RuntimeError(f"Topology counts changed: {topology_network_counts}")
    for topology in EXPECTED_TOPOLOGY_COUNTS:
        observed_ids = {
            row["HoldoutID"] for row in rows if row["Topology"] == topology
        }
        if observed_ids != EXPECTED_HOLDOUT_IDS:
            raise RuntimeError(
                f"Holdout IDs changed for {topology}: {sorted(observed_ids)}"
            )
    endpoint_fields = tuple(
        f"{prefix}{suffix}"
        for prefix in ALL_ARMS
        for suffix in ("Failure", "ServiceLoss")
    )
    runtime_fields = tuple(f"{prefix}RuntimeSeconds" for prefix in ALL_ARMS)
    for row in rows:
        for field in endpoint_fields:
            value = finite_float(row, field)
            if value < -TOL or value > 1.0 + TOL:
                raise RuntimeError(f"Endpoint outside [0,1] in {field}: {value}")
        for field in runtime_fields:
            if finite_float(row, field) < 0.0:
                raise RuntimeError(f"Negative runtime in {field}")
        if int(round(finite_float(row, "NodeCount"))) != 100:
            raise RuntimeError(f"Unexpected node count in {row['NetworkID']}")
        if int(round(finite_float(row, "SnapshotPosition"))) != 66:
            raise RuntimeError(f"Unexpected evaluation snapshot in {row['NetworkID']}")
        if abs(finite_float(row, "SingleKPFScreenEvaluations")) > TOL:
            raise RuntimeError(f"K=0 performed ensemble screening in {row['NetworkID']}")
        if abs(finite_float(row, "SingleKPFRejectedCandidates")) > TOL:
            raise RuntimeError(f"K=0 rejected ensemble candidates in {row['NetworkID']}")
        if int(round(finite_float(row, "EnsembleScreenEvaluations"))) != 147:
            raise RuntimeError(f"K=7 screen count changed in {row['NetworkID']}")
        if int(round(finite_float(row, "EnsembleScreenedCandidateAppearances"))) != 20:
            raise RuntimeError(f"K=7 candidate appearance count changed in {row['NetworkID']}")
        rejected = finite_float(row, "EnsembleRejectedCandidates")
        if rejected < -TOL or rejected > 20.0 + TOL:
            raise RuntimeError(f"Invalid rejected-candidate count in {row['NetworkID']}")
        for prefix in CONTROLLERS:
            for suffix in ("Actions", "Abstentions", "CertificateEvaluations"):
                value = finite_float(row, f"{prefix}{suffix}")
                if value < -TOL or abs(value - round(value)) > TOL:
                    raise RuntimeError(
                        f"Invalid count {prefix}{suffix} in {row['NetworkID']}: {value}"
                    )
            if finite_float(row, f"{prefix}UsedBudget") < -TOL:
                raise RuntimeError(f"Negative used budget for {prefix} in {row['NetworkID']}")
    return rows, summaries


def bootstrap(rows: list[dict[str, str]]) -> list[dict[str, object]]:
    grouped: dict[str, list[dict[str, str]]] = {}
    for row in rows:
        grouped.setdefault(row["NetworkID"], []).append(row)
    networks = sorted(grouped)
    rng = random.Random(BOOTSTRAP_SEED)
    metric_names = tuple(controller_metrics(rows, "SingleKPF"))
    differences = {metric: [] for metric in metric_names}
    marginal = {
        prefix: {metric: [] for metric in metric_names} for prefix in CONTROLLERS
    }
    for _ in range(BOOTSTRAP_REPLICATES):
        selected = [networks[rng.randrange(len(networks))] for _ in networks]
        sample = [row for network in selected for row in grouped[network]]
        values = {prefix: controller_metrics(sample, prefix) for prefix in CONTROLLERS}
        for prefix in CONTROLLERS:
            for metric in metric_names:
                marginal[prefix][metric].append(float(values[prefix][metric]))
        for metric in metric_names:
            differences[metric].append(
                float(values["EnsembleK7"][metric])
                - float(values["SingleKPF"][metric])
            )
    output: list[dict[str, object]] = []
    for prefix in CONTROLLERS:
        for metric in metric_names:
            output.append(
                {
                    "RecordType": "marginal",
                    "ControllerA": prefix,
                    "ControllerB": "",
                    "Metric": metric,
                    "EstimateDefinition": "controller_value",
                    "CI025": percentile(marginal[prefix][metric], 0.025),
                    "CI975": percentile(marginal[prefix][metric], 0.975),
                    "BootstrapReplicates": BOOTSTRAP_REPLICATES,
                    "BootstrapSeed": BOOTSTRAP_SEED,
                }
            )
    for metric in metric_names:
        output.append(
            {
                "RecordType": "paired_difference",
                "ControllerA": "EnsembleK7",
                "ControllerB": "SingleKPF",
                "Metric": metric,
                "EstimateDefinition": "A_minus_B",
                "CI025": percentile(differences[metric], 0.025),
                "CI975": percentile(differences[metric], 0.975),
                "BootstrapReplicates": BOOTSTRAP_REPLICATES,
                "BootstrapSeed": BOOTSTRAP_SEED,
            }
        )
    return output


def long_form_rows(rows: list[dict[str, str]]) -> list[dict[str, object]]:
    output: list[dict[str, object]] = []
    decision_fields = (
        "Actions",
        "UsedBudget",
        "Abstentions",
        "SelectedCandidate",
        "PreinitialCandidate",
        "PreinitialBudget",
        "CertificateEvaluations",
    )
    for row in rows:
        for arm in ALL_ARMS:
            failure = finite_float(row, f"{arm}Failure")
            service = finite_float(row, f"{arm}ServiceLoss")
            record: dict[str, object] = {
                "NetworkID": row["NetworkID"],
                "HoldoutID": row["HoldoutID"],
                "Topology": row["Topology"],
                "NetworkSeed": row["NetworkSeed"],
                "MappingSeed": row["MappingSeed"],
                "Trigger": row["Trigger"],
                "Forcing": row["Forcing"],
                "Controller": arm,
                "Failure": failure,
                "ServiceLoss": service,
                "RuntimeSeconds": finite_float(row, f"{arm}RuntimeSeconds"),
                "FailureBenefitVsUniformPP": 100.0
                * (finite_float(row, "UniformFailure") - failure),
                "ServiceBenefitVsUniformPP": 100.0
                * (finite_float(row, "UniformServiceLoss") - service),
            }
            for field in decision_fields:
                source = f"{arm}{field}"
                record[field] = row[source] if source in row else ""
            if arm == "EnsembleK7":
                record["ScreenEvaluations"] = row["EnsembleScreenEvaluations"]
                record["RejectedCandidates"] = row["EnsembleRejectedCandidates"]
                record["ScreenedCandidateAppearances"] = row[
                    "EnsembleScreenedCandidateAppearances"
                ]
            elif arm == "SingleKPF":
                record["ScreenEvaluations"] = row["SingleKPFScreenEvaluations"]
                record["RejectedCandidates"] = row["SingleKPFRejectedCandidates"]
                record["ScreenedCandidateAppearances"] = 0
            else:
                record["ScreenEvaluations"] = ""
                record["RejectedCandidates"] = ""
                record["ScreenedCandidateAppearances"] = ""
            output.append(record)
    return output


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument(
        "run_dir", type=Path, nargs="?",
        help="Optional original run directory containing per-network outputs.",
    )
    parser.add_argument(
        "--output", type=Path,
        default=PACKAGE_ROOT / "tests" / "output" / "k7_analysis",
        help="Output directory used when analysing the released scenario table.",
    )
    args = parser.parse_args()
    if args.run_dir is None:
        rows = read_csv(PACKAGE_ROOT / "results" / "k7" / "all_scenarios.csv")
        network_summaries = read_csv(
            PACKAGE_ROOT / "results" / "k7" / "network_runtime_summary.csv"
        )
        analysis_dir = args.output.resolve()
    else:
        run_dir = args.run_dir.resolve()
        rows, network_summaries = collect(run_dir)
        analysis_dir = run_dir / "analysis" / "synthetic"
    summaries = []
    for prefix in CONTROLLERS:
        summary = {"Controller": prefix}
        summary.update(controller_metrics(rows, prefix))
        summaries.append(summary)
    stratified_summaries: list[dict[str, object]] = []
    for topology in EXPECTED_TOPOLOGY_COUNTS:
        topology_rows = [row for row in rows if row["Topology"] == topology]
        for prefix in CONTROLLERS:
            summary = {"Topology": topology, "Controller": prefix}
            summary.update(controller_metrics(topology_rows, prefix))
            stratified_summaries.append(summary)
    bootstrap_rows = bootstrap(rows)

    summary_by_controller = {row["Controller"]: row for row in summaries}
    single = summary_by_controller["SingleKPF"]
    k7 = summary_by_controller["EnsembleK7"]
    h1_row = next(
        row
        for row in bootstrap_rows
        if row["RecordType"] == "paired_difference"
        and row["Metric"] == "EitherEndpointAdverseRate"
    )
    h1_supported = (
        float(k7["EitherEndpointAdverseRate"])
        < float(single["EitherEndpointAdverseRate"])
        and float(h1_row["CI975"]) < 0.0
    )
    maxima_non_inferior = (
        float(k7["WorstFailureHarmPP"]) <= float(single["WorstFailureHarmPP"])
        and float(k7["WorstServiceHarmPP"]) <= float(single["WorstServiceHarmPP"])
    )
    at_least_one_maximum_lower = (
        float(k7["WorstFailureHarmPP"]) < float(single["WorstFailureHarmPP"])
        or float(k7["WorstServiceHarmPP"]) < float(single["WorstServiceHarmPP"])
    )
    cvar_non_inferior = (
        float(k7["FailureHarmCVaR95PP"])
        <= float(single["FailureHarmCVaR95PP"])
        and float(k7["ServiceHarmCVaR95PP"])
        <= float(single["ServiceHarmCVaR95PP"])
    )
    at_least_one_cvar_lower = (
        float(k7["FailureHarmCVaR95PP"])
        < float(single["FailureHarmCVaR95PP"])
        or float(k7["ServiceHarmCVaR95PP"])
        < float(single["ServiceHarmCVaR95PP"])
    )
    h2_supported = (
        maxima_non_inferior and at_least_one_maximum_lower and cvar_non_inferior
    )
    h2_partial = (
        not h2_supported
        and maxima_non_inferior
        and not at_least_one_maximum_lower
        and cvar_non_inferior
        and at_least_one_cvar_lower
    )
    h2_status = "full" if h2_supported else ("partial" if h2_partial else "not_supported")
    h3_supported = (
        float(k7["MeanFailureBenefitPP"]) > 0.0
        and float(k7["MeanServiceBenefitPP"]) > 0.0
        and float(k7["AnyAbstentionRate"]) < 0.95
        and float(k7["NonzeroActionRate"]) > 0.05
    )
    decision = {
        "EvidenceRole": "PROSPECTIVE_SYNTHETIC_HOLDOUT",
        "H1Supported": h1_supported,
        "H2Supported": h2_supported,
        "H2PartialSupport": h2_partial,
        "H2Status": h2_status,
        "H3Supported": h3_supported,
        "H1PairedAdverseRateDifferenceCI025": float(h1_row["CI025"]),
        "H1PairedAdverseRateDifferenceCI975": float(h1_row["CI975"]),
        "NetworkCount": EXPECTED_NETWORKS,
        "ScenarioCount": len(rows),
        "BootstrapUnit": "network",
        "BootstrapReplicates": BOOTSTRAP_REPLICATES,
        "BootstrapSeed": BOOTSTRAP_SEED,
        "InterpretationRule": "Report all three hypotheses independently; no rescue by pooling TopoHub.",
    }

    normalized: list[dict[str, object]] = []
    adverse: list[dict[str, object]] = []
    endpoint_ties: list[dict[str, object]] = []
    for row in rows:
        record: dict[str, object] = dict(row)
        for prefix in CONTROLLERS:
            failure_harm = 100.0 * (
                float(row[f"{prefix}Failure"]) - float(row["UniformFailure"])
            )
            service_harm = 100.0 * (
                float(row[f"{prefix}ServiceLoss"])
                - float(row["UniformServiceLoss"])
            )
            record[f"{prefix}FailureHarmPP"] = failure_harm
            record[f"{prefix}ServiceHarmPP"] = service_harm
            record[f"{prefix}EitherEndpointAdverse"] = int(
                failure_harm > 100.0 * TOL or service_harm > 100.0 * TOL
            )
            if record[f"{prefix}EitherEndpointAdverse"]:
                adverse.append(
                    {
                        "Controller": prefix,
                        "NetworkID": row["NetworkID"],
                        "Topology": row["Topology"],
                        "HoldoutID": row["HoldoutID"],
                        "Trigger": row["Trigger"],
                        "Forcing": row["Forcing"],
                        "FailureHarmPP": failure_harm,
                        "ServiceHarmPP": service_harm,
                    }
                )
            failure_tie = abs(failure_harm) <= 100.0 * TOL
            service_tie = abs(service_harm) <= 100.0 * TOL
            if failure_tie or service_tie:
                endpoint_ties.append(
                    {
                        "Controller": prefix,
                        "NetworkID": row["NetworkID"],
                        "Topology": row["Topology"],
                        "HoldoutID": row["HoldoutID"],
                        "Trigger": row["Trigger"],
                        "Forcing": row["Forcing"],
                        "FailureTie": int(failure_tie),
                        "ServiceTie": int(service_tie),
                        "JointTie": int(failure_tie and service_tie),
                    }
                )
        normalized.append(record)

    analysis_dir.mkdir(parents=True, exist_ok=True)
    write_csv(analysis_dir / "summary_by_controller.csv", summaries)
    write_csv(analysis_dir / "summary_by_topology.csv", stratified_summaries)
    write_csv(analysis_dir / "cluster_bootstrap.csv", bootstrap_rows)
    write_csv(analysis_dir / "all_scenarios.csv", normalized)
    write_csv(analysis_dir / "controller_arm_results.csv", long_form_rows(rows))
    write_csv(analysis_dir / "network_runtime_summary.csv", network_summaries)
    write_csv(
        analysis_dir / "adverse_cases.csv",
        adverse,
        (
            "Controller",
            "NetworkID",
            "Topology",
            "HoldoutID",
            "Trigger",
            "Forcing",
            "FailureHarmPP",
            "ServiceHarmPP",
        ),
    )
    write_csv(
        analysis_dir / "endpoint_ties.csv",
        endpoint_ties,
        (
            "Controller",
            "NetworkID",
            "Topology",
            "HoldoutID",
            "Trigger",
            "Forcing",
            "FailureTie",
            "ServiceTie",
            "JointTie",
        ),
    )
    (analysis_dir / "decision.json").write_text(
        json.dumps(decision, ensure_ascii=False, indent=2) + "\n",
        encoding="utf-8",
    )
    lines = [
        "# Stage C prospective synthetic holdout",
        "",
        f"Networks: {EXPECTED_NETWORKS}; scenarios: {len(rows)}.",
        "",
        "| Controller | adverse | worst failure harm pp | worst service harm pp | failure CVaR95 pp | service CVaR95 pp | mean failure benefit pp | mean service benefit pp |",
        "|---|---:|---:|---:|---:|---:|---:|---:|",
    ]
    for row in summaries:
        lines.append(
            "| {Controller} | {EitherEndpointAdverseCount:.0f}/{ScenarioCount:.0f} | "
            "{WorstFailureHarmPP:.4f} | {WorstServiceHarmPP:.4f} | "
            "{FailureHarmCVaR95PP:.4f} | {ServiceHarmCVaR95PP:.4f} | "
            "{MeanFailureBenefitPP:.4f} | {MeanServiceBenefitPP:.4f} |".format(**row)
        )
    lines.extend(
        [
            "",
            f"H1 supported: {h1_supported}.",
            f"H2 status: {h2_status}.",
            f"H3 supported: {h3_supported}.",
            "",
            "The TopoHub replication is not pooled into these decisions.",
        ]
    )
    (analysis_dir / "REPORT.md").write_text("\n".join(lines) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
