"""Reject isolated corruptions of measured Stage 7 evidence."""
from pathlib import Path
import shutil
import tempfile

import report_stage7 as stage


def main():
    reference = stage.BUILD / "reference-100"
    failing = stage.BUILD / "fixed-146"
    activity = next(stage.BUILD.glob("activity-*/workload-0/activity.saif"))
    workload_log = stage.read(activity.parent.parent / "workload-0.log")
    power_log = stage.read(activity.parent / "power.log")
    checks = []

    def rejects(label, action):
        try:
            action()
        except (OSError, ValueError, KeyError):
            checks.append(f"PASS {label}")
        else:
            raise AssertionError(f"Accepted {label}")

    with tempfile.TemporaryDirectory(dir=stage.BUILD, prefix="negative-") as temporary:
        root = Path(temporary)
        fixture = root / "reference-100"
        fixture.mkdir()
        for name in ("timing.log", "runtime_seconds.txt", "timing_summary.rpt", "clocks.rpt",
                     "clock_period.txt", "route_status.rpt", "utilization.rpt", "downstream_reset_paths.csv",
                     "pulse_width.rpt"):
            shutil.copyfile(reference / name, fixture / name)
        assert stage.point(fixture)["Verdict"] == "PASS"

        def altered(name, replacement, label, action=None):
            path = fixture / name
            original = path.read_bytes()
            try:
                if replacement is None:
                    path.unlink()
                else:
                    path.write_text(replacement, encoding="utf-8")
                rejects(label, action or (lambda: stage.point(fixture)))
            finally:
                path.write_bytes(original)

        rejects("missing reference checkpoint", lambda: stage.validate_checkpoint(root / "missing.dcp", 123, "0"*64))
        path = root / "checkpoint.dcp"
        path.write_bytes(b"test fixture")
        rejects("incorrect checkpoint hash", lambda: stage.validate_checkpoint(path, path.stat().st_size, "0"*64))
        timing = stage.read(fixture / "timing_summary.rpt")
        altered("timing_summary.rpt", timing.replace("7a35t-cpg236", "7a100t-csg324"), "incorrect part")
        altered("clock_period.txt", "9.0\n", "incorrect clock period")
        clocks = stage.read(fixture / "clocks.rpt")
        altered("clocks.rpt", clocks+"\nextra_clk 9.000 {0.000 4.500} P {clk}\n", "conflicting clock")
        altered("timing_summary.rpt", None, "missing timing report")
        altered("timing_summary.rpt", "bridge_clk unusable\n", "malformed timing report")
        assert stage.point(failing)["Verdict"] == "FAIL"
        checks.append("PASS negative setup exposed despite successful Vivado completion marker")
        reports = stage.REPORTS
        local_reports = root / "reports"
        local_reports.mkdir()
        try:
            stage.REPORTS = local_reports
            shutil.copyfile(reports / "throughput_results.csv", local_reports / "throughput_results.csv")
            source = stage.read(reports / "performance_transactions.csv").splitlines()
            (local_reports / "performance_transactions.csv").write_text("\n".join(source[:-1]), encoding="utf-8")
            rejects("missing performance transaction", stage.performance)
        finally:
            stage.REPORTS = reports
        rejects("invalid throughput arithmetic", lambda: stage.validate_throughput(32, 10_000, 36))
        rejects("missing power report", lambda: stage.native_power(root / "missing.rpt"))
        saif = root / "bad.saif"
        saif.write_text("incorrect contents")
        rejects("invalid activity file", lambda: stage.validate_activity(saif, workload_log, power_log, 0))
        rejects("failed activity annotation", lambda: stage.validate_activity(
            activity, workload_log, power_log.replace("727 of 944", "0 of 944"), 0))
        saif.write_text(stage.read(activity).replace("INSTANCE  dut", "INSTANCE  wrong_dut"))
        rejects("incorrect activity hierarchy", lambda: stage.validate_activity(saif, workload_log, power_log, 0))
        log = stage.read(fixture / "timing.log")
        altered("timing.log", log.replace("\nSTAGE7_COMPLETE reference 100\n", "\n"), "missing completion marker")
        altered("timing.log", log+"\nEXIT_CODE=TIMEOUT\n", "simulation timeout overrides a success marker")
    stage.note("negative_controls.txt", "\n".join(checks))
    print(f"{len(checks)} negative controls passed")


if __name__ == "__main__":
    main()

