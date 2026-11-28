"""Gate synthesis on fresh historical and reset-specific XSim results."""
from collections import Counter
import csv
import json
from pathlib import Path
import re
import subprocess
import sys

root = Path.cwd()
stage = sys.argv[1] if len(sys.argv) == 2 and sys.argv[1] == "stage8" else "stage6br"
build = root / "build" / stage
reports = root / "reports" / stage


def read(path):
    data = path.read_bytes()
    return data.decode("utf-16" if data.startswith(b"\xff\xfe") else "utf-8-sig")


def load_runner(name):
    runner = json.loads(read(build / f"{name}-runner.log").splitlines()[-1])
    directory = Path(runner["run"])
    verdict = json.loads(read(directory / "verdict.json"))
    if runner["status"] != "PASS" or verdict["status"] != "PASS":
        raise ValueError(f"{name} failed")
    if any(case["status"] != "PASS" for case in verdict["tests"].values()):
        raise ValueError(f"{name} had a failed case")
    return directory, verdict


def require(condition, message):
    if not condition:
        raise ValueError(message)


def write_csv(name, columns, rows):
    with (reports / name).open("w", newline="", encoding="utf-8") as handle:
        writer = csv.writer(handle)
        writer.writerow(columns)
        writer.writerows(rows)


def main():
    unit_run, unit = load_runner("unit")
    integration_run, integration = load_runner("integration")
    legacy_run, legacy = load_runner("legacy")
    enhanced_run, enhanced = load_runner("enhanced")
    replay_run, _ = load_runner("functional-replay")
    subprocess.run(
        [sys.executable, "-B", "scripts/check_stage5_functional_bins.py",
         integration_run, replay_run, reports / "integrated_functional_bins.csv"],
        check=True,
    )
    unit_checks = sum(case["checks"] for case in unit["tests"].values())
    integration_checks = sum(case["checks"] for case in integration["tests"].values())
    deliveries = sum(case["account"]["delivered"] for case in integration["tests"].values())
    require(len(unit["tests"]) == 9 and unit_checks == 3537, "Unit inventory changed")
    require(len(integration["tests"]) == 16 and integration_checks == 36518 and deliveries == 3472,
            "Historical integrated accounting changed")
    require(len(legacy["tests"]) == 3, "Legacy seeds or negative control missing")
    require("negative-control failures=134 (sink_start events=134)" in
            read(legacy_run / "legacy/negative-control.log"), "Legacy negative-control count changed")
    require(len(enhanced["tests"]) == 49 and not enhanced["coverageRequested"],
            "Enhanced suite inventory changed")

    rules, obligations = Counter(), Counter()
    fields = ("created", "completed", "cancelled", "expired", "outstanding", "failures")
    for name, case in enhanced["tests"].items():
        if name.split("/")[0] not in {"integrated", "legacy", "config_lock"} or name.endswith("negative-control"):
            continue
        log = read(enhanced_run / f"{name}.log")
        for rule, hits, failures in re.findall(r"^RULE_REPORT,(R_[A-Z0-9_]+),\d+,(\d+),(\d+)\r?$", log, re.M):
            require(int(failures) == 0, f"{rule} failed")
            rules[rule] += int(hits)
        for key in fields:
            obligations[key] += case["assertion"][key]
    require(len(rules) == 28 and min(rules.values()) > 0, "Missing meaningful assertion activation")
    require(obligations["created"] == obligations["completed"] + obligations["cancelled"],
            "Unaccounted completion obligations")
    require(not any(obligations[k] for k in ("expired", "outstanding", "failures")),
            "Enhanced completion check failed")

    reset_run = Path(read(build / "reset-rtl-runner.log").splitlines()[0])
    reset = json.loads(read(reset_run / "integration-verdict.json"))
    reset_obligations = json.loads(read(reset_run / "assertion-verdict.json"))
    with (reports / "reset_unit_results.csv").open(newline="") as handle:
        controls = list(csv.DictReader(handle))
    require(len(controls) == 4 and all(row["Verdict"] == "PASS" for row in controls),
            "Reset synchronizer unit or controls failed")
    require(reset["status"] == "PASS" and reset["account"]["delivered"] == 20 and
            reset_obligations["cancelled"] > 0, "Reset integration gate failed")

    reset_log = read(reset_run / "integrated.log")
    activation = re.search(r"^RESET_INTEGRATION_ACTIVATION,(\d+),(\d+)\r?$", reset_log, re.M)
    require(activation is not None, "Reset-specific activation evidence missing")
    write_csv("reset_assertion_results.csv", ("Suite", "Check", "Activations", "Failures"),
              [("enhanced historical", rule, hits, 0) for rule, hits in sorted(rules.items())] + [
                  ("reset synchronizer", "external assertions", controls[0]["Assertions"], 0),
                  ("reset synchronizer", "clocked release transitions", controls[0]["Releases"], 0),
                  ("reset synchronizer", "sequence checks", controls[0]["Checks"], 0),
                  ("reset integration", "two-edge release sequence", activation[1], 0),
                  ("reset integration", "each FIFO/default/no-start/sticky check", activation[2], 0),
                  ("reset integration", "completion obligations cancelled", reset_obligations["cancelled"], 0),
              ])
    gate = dict(status="PASS", unitChecks=unit_checks, integrationChecks=integration_checks,
                deliveries=deliveries, functionalBins=1731, legacyCases=3, enhancedCases=49,
                completion=dict(obligations), resetCompletion=reset_obligations,
                resetIntegrationChecks=reset["checks"], resetIntegrationDeliveries=20,
                resetUnitChecks=int(controls[0]["Checks"]),
                runs={label: path.relative_to(root).as_posix() for label, path in
                      (("unit", unit_run), ("integration", integration_run), ("legacy", legacy_run),
                       ("enhanced", enhanced_run), ("reset", reset_run), ("binReplay", replay_run))})
    (reports / "rtl_gate.json").write_text(json.dumps(gate, indent=2) + "\n", encoding="utf-8")
    (reports / "functional_coverage_summary.txt").write_text(
        "All 1,731 mandatory functional bins were freshly observed. See integrated_functional_bins.csv.\n"
        "Stage 4C qualified structural coverage remains blocked. Historical coverage applies to the previous RTL revision.\n",
        encoding="ascii")
    (reports / "rtl_regression_summary.txt").write_text(
        f"{unit_checks} historical unit checks passed across nine benches.\n"
        f"{integration_checks} historical integrated checks passed across 16 scenarios, with {deliveries} deliveries.\n"
        "All 1,536 exhaustive and 1,000 randomized conversions passed.\n"
        "Both legacy seeds and the legacy negative control passed.\n"
        "49 enhanced cases passed with all 28 rules meaningfully activated.\n"
        f"Enhanced completion accounting: {dict(obligations)}\n"
        f"Reset completion accounting: {reset_obligations}\n"
        f"Reset unit and integration check counts: {gate['resetUnitChecks']} and {reset['checks']}.\n",
        encoding="ascii")
    print(json.dumps(gate))


if __name__ == "__main__":
    main()
