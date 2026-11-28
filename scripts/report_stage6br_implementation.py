"""Collect Stage 6B-R implementation metrics from reopened Vivado artifacts."""
import csv
from pathlib import Path
import re
import sys

from check_stage6_implementation import gate, resources, timing


def csv_rows(path):
    with path.open(newline="") as handle:
        return list(csv.DictReader(handle))


def write_rows(path, columns, rows):
    with path.open("w", newline="") as handle:
        writer = csv.writer(handle)
        writer.writerow(columns)
        writer.writerows(rows)


def main():
    impl, reports = map(Path, sys.argv[1:])
    nets = gate(impl)
    previous = Path("reports/stage6")
    logic = ("Slice LUTs", "Slice registers", "LUTRAM sites", "BRAM", "DSP", "BUFG")
    actual = resources((impl / "routed_utilization.rpt").read_text())
    historic = resources((previous / "routed_utilization.rpt").read_text())
    write_rows(reports / "resource_comparison.csv", ("Metric", "Stage6", "Stage6BR", "Delta"),
               [(label, before, after, after - before)
                for label, before, after in zip(logic, historic, actual)])
    names = ("WNS ns", "TNS ns", "Setup failing", "WHS ns", "THS ns", "Hold failing")
    before = timing((previous / "routed_timing_summary.rpt").read_text())
    after = timing((impl / "routed_timing_summary.rpt").read_text())
    write_rows(reports / "timing_comparison.csv", ("Metric", "Stage6", "Stage6BR", "Delta"),
               [(name, old, new, round(new-old, 3)) for name, old, new in zip(names, before, after)])

    original_ports = csv_rows(previous / "rtl_port_inventory.csv") if (previous / "rtl_port_inventory.csv").exists() else None
    ports = csv_rows(impl / "rtl_port_inventory.csv")
    if len(ports) != 55 or (original_ports and original_ports != ports):
        raise ValueError("Top-level port interface changed")
    sync = csv_rows(impl / "routed_synchronizers.csv")
    if len(sync) != 8 or any(row["Site1"] != row["Site2"] for row in sync):
        raise ValueError("Synchronizer placement inventory or colocation changed")
    cells = {row["Cell"]: row for row in csv_rows(impl / "routed_cells.csv")}
    attributes = [(cells[row["First"]]["AsyncReg"], cells[row["Second"]]["AsyncReg"]) for row in sync]
    if any(first != "1" or second != "1" for first, second in attributes):
        raise ValueError("Missing routed ASYNC_REG attribute")
    write_rows(reports / "synchronizer_inventory.csv",
               ("Class", *sync[0].keys(), "FirstAsyncReg", "SecondAsyncReg"),
               [("Reset" if row["First"].startswith("u_reset/") else "Protocol", *row.values(), *flags)
                for row, flags in zip(sync, attributes)])
    external = csv_rows(impl / "external_reset_endpoints.csv")
    downstream = csv_rows(impl / "downstream_reset_paths.csv")
    recovery = min(downstream, key=lambda row: float(row["RecoverySlackNs"]))
    removal = min(downstream, key=lambda row: float(row["RemovalSlackNs"]))
    if len(external) != 2 or float(recovery["RecoverySlackNs"]) < 0 or float(removal["RemovalSlackNs"]) < 0:
        raise ValueError("Reset distribution timing or fanout rejected")
    stats = [float(row[key]) for row in downstream for key in ("MaxDatapathNs", "MinDatapathNs")]
    worst_report = (impl / "reset_recovery.rpt").read_text() + (impl / "reset_removal.rpt").read_text()
    corners = sorted(set(re.findall(r"Path Type:\s+(?:Recovery|Removal) \(([^)]+)\)", worst_report)))
    (reports / "reset_recovery_removal_analysis.txt").write_text(
        f"Routed checkpoint reopened. {nets} routable nets fully routed.\n"
        f"External reset reaches {len(external)} asynchronous synchronizer pins only. "
        "The arrival is intentionally unspecified in the virtual 100 MHz constraints. No reset timing exception was added.\n"
        f"The final reset stage drives {len(downstream)} production asynchronous reset pins.\n"
        f"Worst recovery {recovery['RecoverySlackNs']} ns at {recovery['Pin']}.\n"
        f"Worst removal {removal['RemovalSlackNs']} ns at {removal['Pin']}.\n"
        f"Observed min/max data path delays, including clock-to-Q: {min(stats):.3f} to {max(stats):.3f} ns.\n"
        f"Path types and corners in worst-path reports: {', '.join(corners) or 'see full clock-expanded reports'}.\n"
        "Clock insertion, effective skew and individual route delays are in reset_recovery.rpt and reset_removal.rpt.\n"
        "The reset_interstage.rpt, reset_clock_pulse_width.rpt and reset_exceptions.rpt files preserve dedicated analysis.\n"
        "The unanalyzed external reset arrival and board pulse-width budget remain deployment conditions.\n",
        encoding="ascii",
    )
    print(f"Reopened and checked {nets} routed nets and {len(downstream)} downstream reset pins")


if __name__ == "__main__":
    main()
