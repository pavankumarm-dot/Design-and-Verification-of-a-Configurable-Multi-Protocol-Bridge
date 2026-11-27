"""Extract production-source counts from Vivado 2026.1 XCRG text reports."""

import argparse
import csv
from pathlib import Path
import re


METRICS = {
    "statement": "Total Statements",
    "branch": "Total Branches",
    "condition": "Total Conditions",
    "toggle": "Total Bits",
}
MODULES = set("""
    bridge_top config_register fifo protocol_router bridge_controller uart_rx
    uart_tx spi_slave spi_master i2c_master i2c_slave
""".split())


def compare_reports(rows, before, after):
    groups = {
        name: {(row[1], row[2]): row[3:5] for row in rows if row[0] == name}
        for name in (before, after)
    }
    source, target = groups[before], groups[after]
    if not source or source.keys() != target.keys():
        raise ValueError("Different module or metric inventory")
    for key, (total, covered) in source.items():
        next_total, next_covered = target[key]
        if total != next_total:
            raise ValueError(f"Inconsistent denominator for {key}: {total} vs {next_total}")
        if covered is not None and next_covered < covered:
            raise ValueError(f"Non-monotonic covered count for {key}: {covered} vs {next_covered}")


def validated_counts(report, require_bridge, diagnostic=False):
    dashboard = (report / "dashboard.txt").read_text(encoding="utf-8")
    if not all(f"{metric.title()} Coverage Score" in dashboard for metric in METRICS):
        raise ValueError("Missing dashboard metric")
    if not (report / "dashboard.html").stat().st_size:
        raise ValueError("Empty HTML dashboard")
    modules = set()
    for path in sorted(report.glob("file*.txt")):
        log = path.read_text(encoding="utf-8")
        match = re.search(r"Statement Coverage of File \d+\s*:\s*([^|]+)", log)
        if not match:
            raise ValueError(f"Missing source identity in {path}")
        source = Path(match[1].strip())
        if source.parent.name != "rtl" or source.stem not in MODULES:
            continue
        if source.stem in modules:
            raise ValueError(f"Duplicate RTL file in {report}: {source}")
        modules.add(source.stem)
        for metric, label in METRICS.items():
            if metric == "toggle":
                pattern = r"^\|\s*Total Bits\s*\|\s*(\d+)\s*\|\s*(\d+)\s*\|\s*([\d.]+)\s*\|"
            else:
                pattern = (rf"^\|\s*{label}\s*\|[^\n]+\n(?:[+\-]+\s*\n)+"
                           r"\|\s*(\d+)\s*\|\s*(\d+)\s*\|\s*(\d+)\s*\|\s*([\d.]+)\s*\|")
            count = re.search(pattern, log, re.M)
            if not count:
                yield source.stem, metric, None, None, None, None, "not exposed"
                continue
            total, covered = map(int, count.groups()[:2])
            score = float(count.groups()[-1])
            if (covered > total or (metric != "toggle" and int(count[3]) != total - covered)
                    or not 0 <= score <= 100
                    or (total and abs(score - 100 * covered / total) > 0.021)):
                message = f"Inconsistent {metric} counts in {path}"
                if not diagnostic:
                    raise ValueError(message)
                yield source.stem, metric, None, None, None, None, message
                continue
            yield source.stem, metric, total, covered, total - covered, score if total else None, "valid"
    if not modules or (require_bridge and modules != MODULES):
        raise ValueError(f"Unexpected RTL inventory in {report}: {sorted(modules)}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("index", type=Path, nargs="+")
    parser.add_argument("--output", type=Path, required=True)
    parser.add_argument("--diagnostic", action="store_true", help="Record rejected counts as unavailable")
    parser.add_argument("--compare", nargs=2, metavar=("BASELINE", "CANDIDATE"),
                        help="Reject count changes that invalidate a proposed union")
    args = parser.parse_args()
    rows = []
    for index in args.index:
        with index.open(encoding="utf-8-sig", newline="") as stream:
            for run in csv.DictReader(stream):
                root = Path(run["Path"])
                log = (root / "console.log").read_text(encoding="utf-8")
                if (run["Exit"] != "0" or re.search(r"^\s*(?:ERROR|FATAL):", log, re.M | re.I)
                        or "Code Coverage Report Generation done" not in log):
                    raise ValueError(f"XCRG did not complete successfully: {root}")
                if not (root / "merge/xsim.codeCov/recovered/xsim.CCInfo").stat().st_size:
                    raise ValueError(f"Empty generated database: {root}")
                require_bridge = any(x in run["Id"] for x in ("integrated", "legacy", "tb_top", "config_lock"))
                for row in validated_counts(root / "report/codeCoverageReport", require_bridge, args.diagnostic):
                    rows.append((run["Id"], *row))
    if not rows:
        raise ValueError("Empty report index")
    if args.compare:
        compare_reports(rows, *args.compare)
    with args.output.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(("Report", "Module", "Metric", "Total", "Covered", "Uncovered", "XcrgPercent", "Status"))
        writer.writerows(rows)


if __name__ == "__main__":
    main()
