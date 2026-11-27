"""Validate Vivado 2026.1 XCRG instance counts for the integrated bridge."""
import argparse
import csv
from html import unescape
from pathlib import Path
import re

INSTANCES = {
    "bridge_top": "",
    "config_register": ".u_cfg",
    "fifo": ".u_fifo",
    "protocol_router": ".u_rt",
    "bridge_controller": ".u_ctl",
    "uart_rx": ".u_urx",
    "uart_tx": ".u_utx",
    "spi_slave": ".u_ss",
    "spi_master": ".u_sm",
    "i2c_master": ".u_im",
    "i2c_slave": ".u_is",
}
METRICS = {
    "statement": ("linecov", "Statements"),
    "branch": ("branchcov", "Branches"),
    "condition": ("condcov", "Conditions"),
    "toggle": ("togglecov", "Toggles"),
}
DUT = "tb_bridge_integrated.dut"


def rows(html, table_class):
    tables = re.findall(r"<table\b[^>]*class=['\"]" + table_class
                        + r"['\"][^>]*>(.*?)</table>", html, re.S | re.I)
    for table in tables:
        for row in re.findall(r"<tr\b[^>]*>(.*?)</tr>", table, re.S | re.I):
            yield [unescape(re.sub(r"<[^>]+>", "", item)).strip()
                   for item in re.findall(r"<td\b[^>]*>(.*?)</td>", row, re.S | re.I)]


def validate_counts(total, covered, uncovered, score):
    if not (0 <= covered <= total and uncovered == total - covered
            and 0 <= score <= 100):
        raise ValueError("Inconsistent coverage counts")
    if total and abs(score - 100 * covered / total) > 0.021:
        raise ValueError("Inconsistent coverage percentage")
    return total, covered, uncovered


def instance_sections(html):
    parts = re.split(r"<div\b[^>]*\bid=['\"]instance(\d+)_(linecov|branchcov|condcov|togglecov)['\"][^>]*>",
                     html, flags=re.I)
    sections = {}
    for number, suffix, section in zip(parts[1::3], parts[2::3], parts[3::3]):
        title = re.search(r"Coverage of Instance\s+" + number + r"\s*:\s*([^<]+)", section)
        if not title:
            raise ValueError(f"Missing instance in {suffix} section")
        key = (title[1].strip(), suffix)
        if key in sections:
            raise ValueError(f"Duplicate coverage section {key}")
        sections[key] = section
    return sections


def instance_counts(section, metric):
    label = METRICS[metric][1]
    data = [row for row in rows(section, "fileScoreTable") if row]
    if not data:
        if f"No {label} in Instance" not in section:
            raise ValueError(f"Missing {metric} coverage table")
        return 0, 0, 0
    if metric == "toggle":
        direction_rows = [row for row in data if row[0].startswith(("Bits ", "Total Bits"))]
        by_direction = {row[0]: row[1:] for row in direction_rows}
        if len(by_direction) != len(direction_rows):
            raise ValueError("Duplicate toggle directional subtotal")
        if set(by_direction) != {"Total Bits", "Bits 0->1", "Bits 1->0"}:
            raise ValueError("Missing toggle directional subtotal")
        totals = []
        for key in ("Total Bits", "Bits 0->1", "Bits 1->0"):
            total, covered, score = by_direction[key]
            totals.append(validate_counts(int(total), int(covered), int(total) - int(covered), float(score)))
        if tuple(sum(values) for values in zip(*totals[1:])) != totals[0] or totals[1][0] != totals[2][0]:
            raise ValueError("Inconsistent directional toggle subtotals")
        return totals[0]
    if len(data) != 1:
        raise ValueError(f"Ambiguous {metric} summary")
    total, covered, uncovered, score = data[0][-4:]
    return validate_counts(int(total), int(covered), int(uncovered), float(score))


def read_production(report, root):
    for name in ("dashboard.txt", "dashboard.html", "modinfo.txt", "modules.html"):
        if not (report / name).stat().st_size:
            raise ValueError(f"Empty report {name}")
    dashboard = (report / "dashboard.txt").read_text(encoding="utf-8")
    if any(f"{metric.title()} Coverage Score" not in dashboard for metric in METRICS):
        raise ValueError("Malformed native dashboard")
    module_table = (report / "modules.html").read_text(encoding="utf-8")
    if re.search(r"\b\w+_mcopy\d*\b", module_table):
        raise ValueError("Unexpected native copy instance")
    found = set()
    for row in rows(module_table, "moduleInfosTable"):
        if not row or len(row) != 10:
            continue
        module = Path(row[8].split()[-1].replace("\\", "/")).stem
        if module not in INSTANCES:
            continue
        expected_instance = DUT + INSTANCES[module]
        if row[2] != "1" or row[3] != expected_instance or module in found:
            raise ValueError(f"Unexpected or duplicate production instance for {module}: {row[3]}")
        if Path(row[8]).resolve() != (root / "rtl" / f"{module}.sv").resolve():
            raise ValueError(f"Unexpected production source {row[8]}")
        found.add(module)
        detail = (report / f"mod{int(row[0])}.html").read_text(encoding="utf-8")
        sections = instance_sections(detail)
        if set(sections) != {(expected_instance, suffix) for suffix, _ in METRICS.values()}:
            raise ValueError(f"Incomplete or duplicated instance sections for {module}")
        for metric, (suffix, _) in METRICS.items():
            total, covered, uncovered = instance_counts(sections[expected_instance, suffix], metric)
            yield (module, expected_instance, f"rtl/{module}.sv", metric, covered, total, uncovered)
    if found != INSTANCES.keys():
        raise ValueError(f"Missing production modules: {sorted(INSTANCES.keys() - found)}")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    counts = sorted(read_production(args.report, Path(__file__).resolve().parents[1]))
    with args.output.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(("Module", "Instance", "Source", "Metric", "Covered", "Total", "Uncovered"))
        writer.writerows(counts)


if __name__ == "__main__":
    main()
