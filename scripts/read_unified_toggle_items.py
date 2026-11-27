"""Expand XCRG toggle rows for the fixed bridge elaboration and reconcile subtotals."""
import argparse
import csv
from collections import Counter
from pathlib import Path
import re

from check_unified_coverage import DUT, INSTANCES, instance_counts, instance_sections, read_production, rows

ROOT = Path(__file__).resolve().parents[1]
WHOLE = re.compile(r"All (Other )?bits of ([\w$]+)")
BITS = re.compile(r"([\w$]+)\s+\[(\d+)(?::(\d+))?\]")


def declaration_width(text, module, signal):
    declaration = re.sub(r"\(\*.*?\*\)", "", text.split("//", 1)[0]).strip()
    prefix = re.match(r"(?:input\s+|output\s+)?(?:wire|logic|reg|bit)\s*(?:\[([^]]+)\])?", declaration)
    if not prefix or not re.search(r"\b" + re.escape(signal) + r"\b", declaration[prefix.end():]):
        raise ValueError(f"Unknown declaration width: {module}.{signal}: {text}")
    if module == "fifo" and signal == "mem":
        # bridge_top instantiates WIDTH=8, AW=3. XCRG reports one flattened array.
        return 64
    if module == "fifo" and prefix[1] == "AW:0":
        return 4
    if prefix[1] is None:
        return 1
    fixed = re.fullmatch(r"(\d+):(\d+)", prefix[1])
    if not fixed or int(fixed[2]) != 0:
        raise ValueError(f"Unknown packed range: {module}.{signal}: {text}")
    return int(fixed[1]) + 1


def inventory(module, instance, section):
    total, covered, _ = instance_counts(section, "toggle")
    source = f"rtl/{module}.sv"
    lines = (ROOT / source).read_text().splitlines()
    items = {}
    current_line = None
    other_rows = []
    expanded_rows = []
    for cells in rows(section, "lineTable"):
        if not cells:
            continue
        line, _, label, rise, fall = cells
        if line:
            current_line = int(line)
        if current_line is None or {rise, fall} - {"0", "1"}:
            raise ValueError(f"Unexpected toggle row: {cells}")
        declaration = lines[current_line - 1]
        whole = WHOLE.fullmatch(label)
        selected = BITS.fullmatch(label)
        if whole:
            signal = whole[2]
            width = declaration_width(declaration, module, signal)
            if whole[1]:
                other_rows.append((current_line, declaration, signal, width, label, rise, fall))
                continue
            bit_indices = range(width)
        elif selected:
            signal = selected[1]
            width = declaration_width(declaration, module, signal)
            first, last = sorted((int(selected[2]), int(selected[3] or selected[2])))
            if last >= width:
                raise ValueError(f"Toggle index {last} outside {module}.{signal}")
            bit_indices = range(first, last + 1)
        else:
            raise ValueError(f"Unexpected native toggle item: {label}")
        expanded_rows.append((current_line, declaration, signal, width, label, rise, fall, bit_indices))
    explicit = {}
    for _, _, signal, _, _, _, _, bit_indices in expanded_rows:
        explicit.setdefault(signal, set()).update(bit_indices)
    for line, declaration, signal, width, label, rise, fall in other_rows:
        remaining = sorted(set(range(width)) - explicit.get(signal, set()))
        if not remaining:
            raise ValueError(f"Empty other-bits group for {module}.{signal}")
        expanded_rows.append((line, declaration, signal, width, label, rise, fall, remaining))
    for current_line, declaration, signal, width, label, rise, fall, bit_indices in expanded_rows:
        for bit in bit_indices:
            for direction, hit in (("0-to-1", int(rise)), ("1-to-0", int(fall))):
                item = f"{instance}.{signal}[{bit}]:{direction}"
                if item in items:
                    raise ValueError(f"Duplicate toggle item: {item}")
                items[item] = (item, module, instance, source, current_line, signal,
                               bit, width, direction, hit, label, declaration.strip())
    if len(items) != total or sum(row[9] for row in items.values()) != covered:
        raise ValueError(f"Expanded toggle counts disagree for {module}: "
                         f"{sum(row[9] for row in items.values())}/{len(items)} != {covered}/{total}")
    return items.values()


def write_csv(output, header, contents):
    with output.open("w", encoding="utf-8", newline="") as stream:
        writer = csv.writer(stream)
        writer.writerow(header)
        writer.writerows(contents)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("report", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    list(read_production(args.report, ROOT))
    paths = {DUT + suffix: module for module, suffix in INSTANCES.items()}
    results = []
    for page in args.report.glob("mod[0-9]*.html"):
        for (instance, suffix), section in instance_sections(page.read_text(encoding="utf-8")).items():
            if instance in paths and suffix == "togglecov":
                results.extend(inventory(paths.pop(instance), instance, section))
    if paths:
        raise ValueError(f"Missing toggle pages for {paths}")
    output = args.output
    write_csv(output / "toggle_item_inventory.csv",
              ("Id", "Module", "Instance", "Source", "Line", "Signal", "Bit", "Width",
               "Direction", "Covered", "NativeLabel", "Declaration"), sorted(results))
    by_signal = Counter((row[1], row[2], row[5]) for row in results if not row[9])
    by_module = Counter(row[1] for row in results if not row[9])
    write_csv(output / "toggle_gap_by_signal.csv", ("Module", "Instance", "Signal", "UncoveredDirections"),
              ((*key, count) for key, count in by_signal.most_common()))
    write_csv(output / "toggle_gap_by_module.csv", ("Module", "UncoveredDirections"), by_module.most_common())


if __name__ == "__main__":
    main()
